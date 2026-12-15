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
    where family_id = v_old_family_id and user_id = v_user_id;

    if not exists (
      select 1 from public.family_members
      where family_id = v_old_family_id
    ) then
      delete from public.families where id = v_old_family_id;
    end if;
  end if;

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
  v_has_owner boolean;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select * into v_family
  from public.families f
  where f.invite_code = upper(trim(p_invite_code))
  for update;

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
    where family_id = v_old_family_id and user_id = v_user_id;

    if not exists (
      select 1 from public.family_members
      where family_id = v_old_family_id
    ) then
      delete from public.families where id = v_old_family_id;
    end if;
  end if;

  select exists (
    select 1 from public.family_members
    where family_members.family_id = v_family.id
      and family_members.role = 'owner'
  ) into v_has_owner;

  if v_has_owner then
    my_role := 'member';
  else
    my_role := 'owner';
    update public.families
    set created_by = v_user_id
    where id = v_family.id;
  end if;

  insert into public.family_members (family_id, user_id, role)
  values (v_family.id, v_user_id, my_role);

  family_id := v_family.id;
  family_name := v_family.name;
  invite_code := v_family.invite_code;
  return next;
end;
$$;

revoke all on function public.create_my_family(text) from public;
revoke all on function public.join_family(text) from public;
grant execute on function public.create_my_family(text) to authenticated;
grant execute on function public.join_family(text) to authenticated;
