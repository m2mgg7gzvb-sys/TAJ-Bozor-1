-- Управление администраторами: права, статусы, журнал только на запись.
-- Применено в Supabase (project oseshgeughyegfnuolpx). Существующие функции не удалялись.

-- 1. Закрыть самоповышение роли: пользователь больше не может менять свои
--    is_admin / is_super_admin / is_blocked / is_verified через API.
revoke update, insert on public.profiles from authenticated;
grant update (name, city, phone, avatar_url, phone_verified, theme_mode) on public.profiles to authenticated;
grant insert (id, name, city, phone, avatar_url, phone_verified, theme_mode) on public.profiles to authenticated;

-- 2. Журнал действий: админы только добавляют записи, читает и меняет только главный админ.
drop policy if exists admin_log_admin_all on public.admin_log;
drop policy if exists admin_log_admin_select on public.admin_log;
create policy admin_log_admin_insert on public.admin_log for insert
  to authenticated
  with check (
    exists (select 1 from public.profiles p where p.id = auth.uid() and p.is_admin)
    and (auth.jwt() ->> 'aal') = 'aal2'
  );
create policy admin_log_super_select on public.admin_log for select
  to authenticated
  using (
    exists (select 1 from public.profiles p where p.id = auth.uid() and p.is_super_admin)
    and (auth.jwt() ->> 'aal') = 'aal2'
  );
revoke update, delete, truncate on public.admin_log from authenticated, anon;

-- 3. Права и статус sub-админов.
create table if not exists public.admin_permissions (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  perms text[] not null default '{}',
  status text not null default 'active' check (status in ('active', 'blocked', 'disabled')),
  blocked_until timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid
);
alter table public.admin_permissions enable row level security;
revoke all on public.admin_permissions from anon, authenticated;

create or replace function public.admin_perm_catalog()
returns text[]
language sql
immutable
as $$
  select array[
    'listings.view','listings.create','listings.edit','listings.delete','listings.approve','listings.reject','listings.status',
    'users.view','users.edit','users.block','users.unblock','users.delete',
    'reports.view','reports.handle','reports.close','reports.delete',
    'finance.view_payments','finance.view_stats','finance.refunds','finance.view_transactions','finance.edit',
    'categories.view','categories.create','categories.edit','categories.delete','content.manage',
    'settings.view','settings.edit',
    'admins.view','admins.create','admins.edit','admins.block','admins.delete','admins.perms'
  ]::text[];
$$;

-- Проверка на сервере: главный админ — всё; sub-админ — только выданные права и только при активном статусе.
-- Админ без строки в admin_permissions — старые администраторы, сохраняют прежний полный доступ до настройки.
create or replace function public.has_admin_perm(p text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles pr where pr.id = auth.uid() and pr.is_super_admin = true)
  or (
    exists (select 1 from public.profiles pr where pr.id = auth.uid() and pr.is_admin = true and pr.is_blocked is not true)
    and (
      not exists (select 1 from public.admin_permissions ap where ap.user_id = auth.uid())
      or exists (
        select 1 from public.admin_permissions ap
        where ap.user_id = auth.uid()
          and p = any (ap.perms)
          and (
            ap.status = 'active'
            or (ap.status = 'blocked' and ap.blocked_until is not null and ap.blocked_until <= now())
          )
      )
    )
  );
$$;

create or replace function public.is_super_admin_caller()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select is_super_admin from public.profiles where id = auth.uid()), false);
$$;

-- Список админов для главного админа.
create or replace function public.admin_list_admins()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare res jsonb;
begin
  if not public.is_super_admin_caller() then raise exception 'not allowed'; end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id,
      'name', p.name,
      'public_id', p.public_id,
      'is_super', p.is_super_admin,
      'created_at', p.created_at,
      'last_seen_at', p.last_seen_at,
      'perms', coalesce(ap.perms, '{}'),
      'status', coalesce(ap.status, 'active'),
      'blocked_until', ap.blocked_until,
      'legacy', ap.user_id is null
    ) order by p.created_at), '[]'::jsonb)
  into res
  from public.profiles p
  left join public.admin_permissions ap on ap.user_id = p.id
  where p.is_admin or p.is_super_admin;
  return res;
end $$;

-- Назначить существующего пользователя админом (без права выдать себе роль).
create or replace function public.admin_grant_admin(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare tgt record;
begin
  if not public.is_super_admin_caller() then raise exception 'not allowed'; end if;
  if p_user = auth.uid() then raise exception 'cannot change yourself'; end if;
  select * into tgt from public.profiles where id = p_user;
  if not found then raise exception 'user not found'; end if;
  if tgt.is_super_admin then raise exception 'cannot change owner'; end if;
  if tgt.is_admin then return; end if;

  update public.profiles set is_admin = true where id = p_user;
  insert into public.admin_permissions (user_id, perms, status, updated_by)
  values (p_user, '{}', 'active', auth.uid())
  on conflict (user_id) do nothing;

  insert into public.admin_log (admin_id, action, note, to_value)
  values (auth.uid(), 'admin_granted', tgt.public_id, 'admin');
end $$;

-- Изменить права, статус и срок блокировки sub-админа.
create or replace function public.admin_set_access(
  p_user uuid,
  p_perms text[],
  p_status text,
  p_until timestamptz default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  tgt record;
  old_perms text[];
  old_status text;
begin
  if not public.is_super_admin_caller() then raise exception 'not allowed'; end if;
  if p_user = auth.uid() then raise exception 'cannot change yourself'; end if;
  if p_status not in ('active', 'blocked', 'disabled') then raise exception 'bad status'; end if;
  if p_perms is null or not (p_perms <@ public.admin_perm_catalog()) then raise exception 'bad permissions'; end if;

  select * into tgt from public.profiles where id = p_user;
  if not found or not tgt.is_admin then raise exception 'not an admin'; end if;
  if tgt.is_super_admin then raise exception 'cannot change owner'; end if;

  select ap.perms, ap.status into old_perms, old_status from public.admin_permissions ap where ap.user_id = p_user;

  insert into public.admin_permissions (user_id, perms, status, blocked_until, updated_at, updated_by)
  values (p_user, p_perms, p_status, case when p_status = 'blocked' then p_until else null end, now(), auth.uid())
  on conflict (user_id) do update set
    perms = excluded.perms,
    status = excluded.status,
    blocked_until = excluded.blocked_until,
    updated_at = now(),
    updated_by = auth.uid();

  -- Блокировка или отключение завершает все сессии админа.
  if p_status <> 'active' then
    delete from auth.sessions where user_id = p_user;
  end if;

  insert into public.admin_log (admin_id, action, note, from_value, to_value)
  values (
    auth.uid(),
    'admin_access_changed',
    tgt.public_id,
    jsonb_build_object('perms', coalesce(old_perms, '{}'), 'status', coalesce(old_status, 'active'))::text,
    jsonb_build_object('perms', p_perms, 'status', p_status, 'until', p_until)::text
  );
end $$;

-- Снять роль админа: сессии завершаются, права удаляются.
create or replace function public.admin_revoke_admin(p_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare tgt record;
begin
  if not public.is_super_admin_caller() then raise exception 'not allowed'; end if;
  if p_user = auth.uid() then raise exception 'cannot change yourself'; end if;
  select * into tgt from public.profiles where id = p_user;
  if not found then raise exception 'user not found'; end if;
  if tgt.is_super_admin then raise exception 'cannot change owner'; end if;

  update public.profiles set is_admin = false where id = p_user;
  delete from public.admin_permissions where user_id = p_user;
  delete from auth.sessions where user_id = p_user;

  insert into public.admin_log (admin_id, action, note, from_value, to_value)
  values (auth.uid(), 'admin_revoked', tgt.public_id, 'admin', 'user');
end $$;

-- Права вызываются из клиента, поэтому закрываем прямой доступ к функциям-помощникам для анонимов.
revoke all on function public.has_admin_perm(text) from public, anon;
revoke all on function public.is_super_admin_caller() from public, anon;
revoke all on function public.admin_list_admins() from public, anon;
revoke all on function public.admin_grant_admin(uuid) from public, anon;
revoke all on function public.admin_set_access(uuid, text[], text, timestamptz) from public, anon;
revoke all on function public.admin_revoke_admin(uuid) from public, anon;
grant execute on function public.has_admin_perm(text) to authenticated;
grant execute on function public.is_super_admin_caller() to authenticated;
grant execute on function public.admin_list_admins() to authenticated;
grant execute on function public.admin_grant_admin(uuid) to authenticated;
grant execute on function public.admin_set_access(uuid, text[], text, timestamptz) to authenticated;
grant execute on function public.admin_revoke_admin(uuid) to authenticated;

-- 4. Серверная проверка для существующей функции блокировки пользователей.
create or replace function public.admin_set_blocked(p_user uuid, p_blocked boolean)
returns void
language plpgsql
security definer
set search_path = public, auth
as $function$
begin
  if not public.has_admin_perm(case when p_blocked then 'users.block' else 'users.unblock' end) then
    raise exception 'not allowed';
  end if;
  if p_user = auth.uid() then raise exception 'cannot block yourself'; end if;
  update public.profiles set is_blocked = p_blocked where id = p_user;
  update auth.users
     set banned_until = case when p_blocked then 'infinity'::timestamptz else null end
   where id = p_user;
end;
$function$;
