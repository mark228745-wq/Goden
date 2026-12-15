grant select, insert, update, delete on public.device_tokens to authenticated;

create or replace function public.get_or_create_my_family()
returns table (family_id uuid, family_name text, invite_code text, my_role text)
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_user_id uuid := auth.uid();
  v_family_id uuid;
  v_family_name text;
  v_invite_code text;
  v_my_role text;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select f.id, f.name, f.invite_code, fm.role
    into v_family_id, v_family_name, v_invite_code, v_my_role
  from public.family_members fm
  join public.families f on f.id = fm.family_id
  where fm.user_id = v_user_id;

  if found then
    family_id := v_family_id;
    family_name := v_family_name;
    invite_code := v_invite_code;
    my_role := v_my_role;
    return next;
    return;
  end if;

  insert into public.families (name, created_by)
  values ('Моя семья', v_user_id)
  returning id, name, families.invite_code
    into v_family_id, v_family_name, v_invite_code;

  insert into public.family_members (family_id, user_id, role)
  values (v_family_id, v_user_id, 'owner');

  family_id := v_family_id;
  family_name := v_family_name;
  invite_code := v_invite_code;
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
  v_new_family_id uuid;
  v_new_family_name text;
  v_new_invite_code text;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if nullif(trim(p_name), '') is null then
    raise exception 'Family name is required';
  end if;

  select fm.family_id into v_old_family_id
  from public.family_members fm
  where fm.user_id = v_user_id;

  if v_old_family_id is not null then
    update public.family_members next_member
    set role = 'owner'
    where next_member.family_id = v_old_family_id
      and next_member.user_id = (
        select other_member.user_id
        from public.family_members other_member
        where other_member.family_id = v_old_family_id
          and other_member.user_id <> v_user_id
        order by other_member.joined_at
        limit 1
      )
      and exists (
        select 1 from public.family_members current_member
        where current_member.family_id = v_old_family_id
          and current_member.user_id = v_user_id
          and current_member.role = 'owner'
      )
    returning next_member.user_id into v_new_owner_id;

    if found then
      update public.families
      set created_by = v_new_owner_id
      where id = v_old_family_id and created_by = v_user_id;
    end if;

    delete from public.family_members
    where family_members.family_id = v_old_family_id
      and family_members.user_id = v_user_id;

    if not exists (
      select 1 from public.family_members fm
      where fm.family_id = v_old_family_id
    ) then
      delete from public.families where id = v_old_family_id;
    end if;
  end if;

  insert into public.families (name, created_by)
  values (trim(p_name), v_user_id)
  returning id, name, families.invite_code
    into v_new_family_id, v_new_family_name, v_new_invite_code;

  insert into public.family_members (family_id, user_id, role)
  values (v_new_family_id, v_user_id, 'owner');

  family_id := v_new_family_id;
  family_name := v_new_family_name;
  invite_code := v_new_invite_code;
  my_role := 'owner';
  return next;
end;
$$;

revoke all on function public.get_or_create_my_family() from public;
revoke all on function public.create_my_family(text) from public;
grant execute on function public.get_or_create_my_family() to authenticated;
grant execute on function public.create_my_family(text) to authenticated;
