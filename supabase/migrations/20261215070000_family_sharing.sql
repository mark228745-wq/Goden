create table if not exists public.families (
  id uuid primary key default gen_random_uuid(),
  name text not null default 'Моя семья',
  invite_code text not null unique default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12)),
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.family_members (
  family_id uuid not null references public.families(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'member')),
  joined_at timestamptz not null default now(),
  primary key (family_id, user_id)
);

create unique index if not exists family_members_one_family_per_user
  on public.family_members (user_id);
create index if not exists family_members_by_family
  on public.family_members (family_id);

alter table public.families enable row level security;
alter table public.family_members enable row level security;
revoke all on public.families, public.family_members from anon, authenticated;
grant select on public.families, public.family_members to authenticated;

create or replace function public.is_my_family(p_family_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select exists (
    select 1 from public.family_members fm
    where fm.family_id = p_family_id and fm.user_id = auth.uid()
  );
$$;

revoke all on function public.is_my_family(uuid) from public;
grant execute on function public.is_my_family(uuid) to authenticated;

drop policy if exists families_member_read on public.families;
create policy families_member_read on public.families
  for select to authenticated
  using (public.is_my_family(id));

drop policy if exists family_members_read on public.family_members;
create policy family_members_read on public.family_members
  for select to authenticated
  using (public.is_my_family(family_id));

drop policy if exists profiles_family_read on public.profiles;
create policy profiles_family_read on public.profiles
  for select to authenticated
  using (
    id = auth.uid()
    or exists (
      select 1
      from public.family_members mine
      join public.family_members member on member.family_id = mine.family_id
      where mine.user_id = auth.uid() and member.user_id = profiles.id
    )
  );

create or replace function public.get_or_create_my_family()
returns table (family_id uuid, family_name text, invite_code text, my_role text)
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select f.id, f.name, f.invite_code, fm.role
    into family_id, family_name, invite_code, my_role
  from public.family_members fm
  join public.families f on f.id = fm.family_id
  where fm.user_id = v_user_id;

  if found then
    return next;
    return;
  end if;

  insert into public.families (name, created_by)
  values ('Моя семья', v_user_id)
  returning id, name, families.invite_code
    into family_id, family_name, invite_code;

  insert into public.family_members (family_id, user_id, role)
  values (family_id, v_user_id, 'owner');
  my_role := 'owner';
  return next;
end;
$$;

create or replace function public.create_my_family(p_name text)
returns table (family_id uuid, family_name text, invite_code text, my_role text)
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user_id uuid := auth.uid();
  v_old_family_id uuid;
  v_new_owner_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if nullif(trim(p_name), '') is null then
    raise exception 'Family name is required';
  end if;

  update public.family_members next_member
  set role = 'owner'
  where next_member.user_id = (
    select other_member.user_id
    from public.family_members other_member
    where other_member.family_id = next_member.family_id
      and other_member.user_id <> v_user_id
    order by other_member.joined_at
    limit 1
  )
    and exists (
      select 1 from public.family_members current_member
      where current_member.family_id = next_member.family_id
        and current_member.user_id = v_user_id
        and current_member.role = 'owner'
    )
  returning next_member.family_id, next_member.user_id
    into v_old_family_id, v_new_owner_id;

  if found then
    update public.families
    set created_by = v_new_owner_id
    where id = v_old_family_id and created_by = v_user_id;
  end if;

  delete from public.family_members where user_id = v_user_id;

  insert into public.families (name, created_by)
  values (trim(p_name), v_user_id)
  returning id, name, families.invite_code
    into family_id, family_name, invite_code;

  insert into public.family_members (family_id, user_id, role)
  values (family_id, v_user_id, 'owner');
  my_role := 'owner';
  return next;
end;
$$;

create or replace function public.join_family(p_invite_code text)
returns table (family_id uuid, family_name text, invite_code text, my_role text)
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user_id uuid := auth.uid();
  v_family public.families%rowtype;
  v_old_family_id uuid;
  v_new_owner_id uuid;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select * into v_family
  from public.families f
  where f.invite_code = upper(trim(p_invite_code));

  if not found then
    raise exception 'Invite code not found';
  end if;

  select fm.role into my_role
  from public.family_members fm
  where fm.user_id = v_user_id and fm.family_id = v_family.id;
  if found then
    family_id := v_family.id;
    family_name := v_family.name;
    invite_code := v_family.invite_code;
    return next;
    return;
  end if;

  update public.family_members next_member
  set role = 'owner'
  where next_member.user_id = (
    select other_member.user_id
    from public.family_members other_member
    where other_member.family_id = next_member.family_id
      and other_member.user_id <> v_user_id
    order by other_member.joined_at
    limit 1
  )
    and exists (
      select 1 from public.family_members current_member
      where current_member.family_id = next_member.family_id
        and current_member.user_id = v_user_id
        and current_member.role = 'owner'
    )
  returning next_member.family_id, next_member.user_id
    into v_old_family_id, v_new_owner_id;

  if found then
    update public.families
    set created_by = v_new_owner_id
    where id = v_old_family_id and created_by = v_user_id;
  end if;

  delete from public.family_members where user_id = v_user_id;
  insert into public.family_members (family_id, user_id, role)
  values (v_family.id, v_user_id, 'member');

  family_id := v_family.id;
  family_name := v_family.name;
  invite_code := v_family.invite_code;
  my_role := 'member';
  return next;
end;
$$;

revoke all on function public.get_or_create_my_family() from public;
revoke all on function public.create_my_family(text) from public;
revoke all on function public.join_family(text) from public;
grant execute on function public.get_or_create_my_family() to authenticated;
grant execute on function public.create_my_family(text) to authenticated;
grant execute on function public.join_family(text) to authenticated;

drop policy if exists products_family_read on public.products;
create policy products_family_read on public.products
  for select to authenticated
  using (
    user_id = auth.uid()
    or exists (
      select 1
      from public.family_members mine
      join public.family_members owner on owner.family_id = mine.family_id
      where mine.user_id = auth.uid() and owner.user_id = products.user_id
    )
  );

drop policy if exists products_family_edit on public.products;
create policy products_family_edit on public.products
  for update to authenticated
  using (
    user_id = auth.uid()
    or exists (
      select 1
      from public.family_members mine
      join public.family_members owner on owner.family_id = mine.family_id
      where mine.user_id = auth.uid() and owner.user_id = products.user_id
    )
  )
  with check (
    user_id = auth.uid()
    or exists (
      select 1
      from public.family_members mine
      join public.family_members owner on owner.family_id = mine.family_id
      where mine.user_id = auth.uid() and owner.user_id = products.user_id
    )
  );

drop policy if exists products_family_add on public.products;
create policy products_family_add on public.products
  for insert to authenticated
  with check (user_id = auth.uid());

drop policy if exists product_history_family_read on public.product_history;
create policy product_history_family_read on public.product_history
  for select to authenticated
  using (
    user_id = auth.uid()
    or exists (
      select 1
      from public.family_members mine
      join public.family_members owner on owner.family_id = mine.family_id
      where mine.user_id = auth.uid() and owner.user_id = product_history.user_id
    )
  );

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'products'
     ) then
    alter publication supabase_realtime add table public.products;
  end if;
end;
$$;
