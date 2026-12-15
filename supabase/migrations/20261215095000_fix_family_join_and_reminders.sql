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
  v_role text;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select f.* into v_family
  from public.families f
  where f.invite_code = upper(trim(p_invite_code))
  for update;

  if not found then
    raise exception 'Invite code not found';
  end if;

  select fm.role into v_role
  from public.family_members fm
  where fm.user_id = v_user_id
    and fm.family_id = v_family.id;

  if found then
    family_id := v_family.id;
    family_name := v_family.name;
    invite_code := v_family.invite_code;
    my_role := v_role;
    return next;
    return;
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
        select 1
        from public.family_members current_member
        where current_member.family_id = v_old_family_id
          and current_member.user_id = v_user_id
          and current_member.role = 'owner'
      )
    returning next_member.user_id into v_new_owner_id;

    if found then
      update public.families
      set created_by = v_new_owner_id
      where id = v_old_family_id
        and created_by = v_user_id;
    end if;

    delete from public.family_members old_member
    where old_member.family_id = v_old_family_id
      and old_member.user_id = v_user_id;

    if not exists (
      select 1
      from public.family_members remaining_member
      where remaining_member.family_id = v_old_family_id
    ) then
      delete from public.families old_family
      where old_family.id = v_old_family_id;
    end if;
  end if;

  if exists (
    select 1
    from public.family_members existing_owner
    where existing_owner.family_id = v_family.id
      and existing_owner.role = 'owner'
  ) then
    v_role := 'member';
  else
    v_role := 'owner';
    update public.families target_family
    set created_by = v_user_id
    where target_family.id = v_family.id;
  end if;

  insert into public.family_members (family_id, user_id, role)
  values (v_family.id, v_user_id, v_role);

  family_id := v_family.id;
  family_name := v_family.name;
  invite_code := v_family.invite_code;
  my_role := v_role;
  return next;
end;
$$;

revoke all on function public.join_family(text) from public;
grant execute on function public.join_family(text) to authenticated;
