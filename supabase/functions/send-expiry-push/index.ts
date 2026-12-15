// send-expiry-push: серверные push (Pushy) о продуктах с истекающим сроком.
// Вызывается по расписанию (pg_cron раз в час). Защита: заголовок x-cron-secret.
// Секреты (Supabase -> Edge Functions -> Secrets): CRON_SECRET, PUSHY_API_KEY.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

/** Локальные дата (ГГГГ-ММ-ДД) и час в часовом поясе пользователя. */
function localNow(tz: string): { date: string; hour: number } {
  let zone = tz;
  try { new Intl.DateTimeFormat("en-US", { timeZone: zone }); } catch { zone = "UTC"; }
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: zone, year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", hour12: false,
  }).formatToParts(new Date());
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? "0";
  return { date: `${get("year")}-${get("month")}-${get("day")}`, hour: Number(get("hour")) % 24 };
}

function dayDiff(from: string, to: string): number {
  return Math.round((Date.parse(to + "T00:00:00Z") - Date.parse(from + "T00:00:00Z")) / 86400000);
}

function when(d: number): string {
  return d === 0 ? "сегодня" : d === 1 ? "завтра" : `через ${d} дн.`;
}

Deno.serve(async (req) => {
  const secret = Deno.env.get("CRON_SECRET");
  const pushyKey = Deno.env.get("PUSHY_API_KEY");
  if (!secret || !pushyKey) {
    return json({ code: "not_configured", message: "Не заданы CRON_SECRET / PUSHY_API_KEY" }, 503);
  }
  if (req.headers.get("x-cron-secret") !== secret) return json({ code: "unauthorized" }, 401);

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: settings, error } = await admin
    .from("reminder_settings")
    .select("user_id, days_before, remind_time, timezone")
    .eq("push_enabled", true);
  if (error) return json({ code: "db_error", message: error.message }, 500);

  const { data: memberships, error: membershipsError } = await admin
    .from("family_members")
    .select("family_id, user_id");
  if (membershipsError) {
    return json({ code: "db_error", message: membershipsError.message }, 500);
  }
  const usersByFamily = new Map<string, string[]>();
  const familyByUser = new Map<string, string>();
  for (const membership of memberships ?? []) {
    const users = usersByFamily.get(membership.family_id) ?? [];
    users.push(membership.user_id);
    usersByFamily.set(membership.family_id, users);
    familyByUser.set(membership.user_id, membership.family_id);
  }

  const stats = { users: 0, sent: 0, failed: 0, removedTokens: 0 };

  for (const s of settings ?? []) {
    const now = localNow(s.timezone ?? "UTC");
    const wantHour = Number(String(s.remind_time ?? "09:00").split(":")[0]);
    if (now.hour !== wantHour) continue;

    const days: number[] = Array.isArray(s.days_before) ? s.days_before : [3, 1, 0];
    if (days.length === 0) continue;
    const maxDays = Math.max(...days);
    const limit = new Date(Date.parse(now.date + "T00:00:00Z") + maxDays * 86400000).toISOString().slice(0, 10);

    const familyId = familyByUser.get(s.user_id);
    const ownerIds = familyId ? usersByFamily.get(familyId) ?? [s.user_id] : [s.user_id];
    const { data: products, error: productsError } = await admin
      .from("products")
      .select("name, expiry_date")
      .in("user_id", ownerIds)
      .eq("status", "active")
      .gte("expiry_date", now.date)
      .lte("expiry_date", limit)
      .order("expiry_date");
    if (productsError) {
      stats.failed++;
      console.error("Could not load expiry products.");
      continue;
    }
    const hits = (products ?? [])
      .map((p: any) => ({ name: p.name as string, d: dayDiff(now.date, p.expiry_date) }))
      .filter((p) => days.includes(p.d));
    if (hits.length === 0) continue;

    const { data: tokens } = await admin.from("device_tokens").select("token").eq("user_id", s.user_id);
    if (!tokens || tokens.length === 0) continue;
    const list = tokens.map((t: any) => t.token as string);

    const shown = hits.slice(0, 3).map((h) => `${h.name} — ${when(h.d)}`).join(", ");
    const body = hits.length > 3 ? `${shown} и ещё ${hits.length - 3}` : shown;
    stats.users++;

    const title = "Скоро истекает срок годности";
    let res: Response;
    try {
      res = await fetch(`https://api.pushy.me/push?api_key=${encodeURIComponent(pushyKey)}`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          to: list,
          data: { title, body, message: body, type: "expiry" },
          notification: { title, body, sound: "default" },
          time_to_live: 86400,
          collapse_key: "expiry",
        }),
        signal: AbortSignal.timeout(15000),
      });
    } catch {
      console.error("Pushy API request failed to connect.");
      stats.failed += list.length;
      continue;
    }

    const txt = await res.text();
    let j: any = null;
    try { j = JSON.parse(txt); } catch { /* not json */ }

    if (res.ok && j?.success) {
      const failed: string[] = Array.isArray(j?.info?.failed) ? j.info.failed : [];
      stats.sent += Math.max(0, list.length - failed.length);
      if (failed.length) {
        await admin.from("device_tokens").delete().in("token", failed);
        stats.removedTokens += failed.length;
      }
    } else if (j?.code === "NO_RECIPIENTS") {
      // все токены недействительны — чистим
      await admin.from("device_tokens").delete().in("token", list);
      stats.removedTokens += list.length;
    } else {
      stats.failed += list.length;
      console.error("pushy error", res.status, txt.slice(0, 300));
    }
  }
  return json({ ok: true, ...stats });
});
