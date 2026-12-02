-- Права на объявления (одобрение и отклонение отдельно) и поддержку.
-- Применено в Supabase (project oseshgeughyegfnuolpx) после admin_enforce.sql.

-- 1. Новое право поддержки в каталоге.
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
    'admins.view','admins.create','admins.edit','admins.block','admins.delete','admins.perms',
    'support.reply'
  ]::text[];
$$;

-- 2. Поддержка: читать и отвечать может тот, у кого есть support.reply.
create or replace function public.is_support_agent()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.has_admin_perm('support.reply');
$$;

-- 3. Смена статуса обращения: та же проверка по праву.
do $$
declare
  f record;
  newdef text;
begin
  for f in select p.oid, pg_get_functiondef(p.oid) as def
           from pg_proc p
           where p.pronamespace = 'public'::regnamespace and p.proname = 'set_ticket_status' loop
    newdef := replace(f.def, 'if me.is_admin is not true then',
                      'if not public.has_admin_perm(''support.reply'') then');
    if newdef = f.def then
      raise exception 'set_ticket_status check not found';
    end if;
    execute newdef;
  end loop;
end $$;

alter policy admin_create_support_for_user on public.conversations
  with check (kind = 'support' and public.has_admin_perm('support.reply') and (auth.jwt() ->> 'aal') = 'aal2');

-- 4. Одобрение / отклонение / скрытие объявления: право выбирается по новому статусу, на сервере.
create or replace function public.admin_set_listing_status(p_id uuid, p_status text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  need text;
begin
  if (auth.jwt() ->> 'aal') is distinct from 'aal2' then raise exception 'mfa required'; end if;
  if p_status not in ('active', 'blocked', 'hidden', 'frozen') then raise exception 'bad status'; end if;
  need := case p_status
    when 'active' then 'listings.approve'
    when 'blocked' then 'listings.reject'
    else 'listings.status'
  end;
  if not public.has_admin_perm(need) then raise exception 'not allowed'; end if;
  update public.listings set status = p_status, admin_note = p_note where id = p_id;
  if not found then raise exception 'listing not found'; end if;
end $$;

revoke all on function public.admin_set_listing_status(uuid, text, text) from public, anon;
grant execute on function public.admin_set_listing_status(uuid, text, text) to authenticated;

-- Прямого обновления объявлений админом больше нет: только через RPC выше.
drop policy if exists listings_admin_update on public.listings;
