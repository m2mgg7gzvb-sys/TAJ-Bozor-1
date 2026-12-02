-- Проверка прав sub-админов на сервере во всех админских функциях и политиках.
-- Применено в Supabase (project oseshgeughyegfnuolpx) после admin_roles.sql.
-- Легаси-админы (без строки в admin_permissions) и главный админ сохраняют полный доступ.
-- Не покрыто: set_ticket_status / is_support_agent (поддержка) — права поддержки ещё не в каталоге.

-- 1. Функции: прежняя проверка is_admin заменена на has_admin_perm('право').
do $$
declare
  spec record;
  f record;
  newdef text;
begin
  for spec in select * from (values
    ('admin_broadcast','content.manage'),
    ('admin_confirm_topup','finance.edit'),
    ('admin_feed_and_chats','reports.view'),
    ('admin_notify_owner','reports.handle'),
    ('admin_online_now','users.view'),
    ('admin_stats','users.view'),
    ('admin_work_stats','admins.view'),
    ('admin_set_verified','users.edit'),
    ('admin_hide_user_listings','listings.status'),
    ('admin_unhide_user_listings','listings.status')
  ) as v(fname, perm) loop
    for f in select p.oid, pg_get_functiondef(p.oid) as def
             from pg_proc p
             where p.pronamespace = 'public'::regnamespace and p.proname = spec.fname loop
      newdef := regexp_replace(f.def,
        'if not exists \(select 1 from public\.profiles( p)? where (p\.)?id = auth\.uid\(\) and (p\.)?is_admin = true\) then',
        'if not public.has_admin_perm(''' || spec.perm || ''') then', 'g');
      newdef := regexp_replace(newdef,
        'if not public\.is_admin_caller\(\) then',
        'if not public.has_admin_perm(''' || spec.perm || ''') then', 'g');
      if newdef = f.def then
        raise exception 'no check replaced in %', spec.fname;
      end if;
      execute newdef;
    end loop;
  end loop;
end $$;

-- 2. Политики RLS (aal2 там, где было).
alter policy admin_create_support_for_user on public.conversations with check (kind = 'support' and public.has_admin_perm('reports.handle') and (auth.jwt() ->> 'aal') = 'aal2');
alter policy app_errors_admin_select on public.app_errors using (public.has_admin_perm('settings.view'));
alter policy complaints_admin_select on public.complaints using (public.has_admin_perm('reports.view'));
alter policy complaints_admin_update on public.complaints using (public.has_admin_perm('reports.handle') and (auth.jwt() ->> 'aal') = 'aal2') with check (public.has_admin_perm('reports.handle') and (auth.jwt() ->> 'aal') = 'aal2');
alter policy credit_app_admin_select on public.credit_applications using (public.has_admin_perm('finance.view_payments') and (auth.jwt() ->> 'aal') = 'aal2');
alter policy "images: админ добавлять" on public.listing_images with check (public.has_admin_perm('listings.edit'));
alter policy "images: админ обновлять" on public.listing_images using (public.has_admin_perm('listings.edit')) with check (public.has_admin_perm('listings.edit'));
alter policy "images: админ удалять" on public.listing_images using (public.has_admin_perm('listings.edit'));
alter policy reports_admin_all on public.listing_reports using (public.has_admin_perm('reports.view') and (auth.jwt() ->> 'aal') = 'aal2') with check (public.has_admin_perm('reports.handle') and (auth.jwt() ->> 'aal') = 'aal2');
alter policy listings_admin_read on public.listings using (public.has_admin_perm('listings.view'));
alter policy listings_admin_update on public.listings using (public.has_admin_perm('listings.edit') and (auth.jwt() ->> 'aal') = 'aal2') with check (public.has_admin_perm('listings.edit') and (auth.jwt() ->> 'aal') = 'aal2');
alter policy notifications_admin_insert on public.notifications with check (public.has_admin_perm('reports.handle') and (auth.jwt() ->> 'aal') = 'aal2');
alter policy review_appeal_admin_all on public.review_appeals using (public.has_admin_perm('reports.view') and (auth.jwt() ->> 'aal') = 'aal2') with check (public.has_admin_perm('reports.handle') and (auth.jwt() ->> 'aal') = 'aal2');
alter policy reviews_admin_delete on public.reviews using (public.has_admin_perm('content.manage') and (auth.jwt() ->> 'aal') = 'aal2');

-- 3. Какие права есть у текущего пользователя (для скрытия разделов в панели).
create or replace function public.admin_my_perms()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'is_super', public.is_super_admin_caller(),
    'perms', coalesce(
      (select jsonb_agg(p) from unnest(public.admin_perm_catalog()) p where public.has_admin_perm(p)),
      '[]'::jsonb)
  );
$$;
revoke all on function public.admin_my_perms() from public, anon;
grant execute on function public.admin_my_perms() to authenticated;
