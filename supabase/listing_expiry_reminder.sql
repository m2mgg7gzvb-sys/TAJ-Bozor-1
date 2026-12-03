-- Напоминание за 3 дня до истечения объявления — тем, кто добавил его в избранное.
-- Уведомление «Срок объявления истёк» больше не уходит избранным; владельцу остаётся.

-- 1. Триггер статусов: при истечении избранным ничего не отправляем.
create or replace function public.notify_listing_status_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if old.status is not distinct from new.status then
    return new;
  end if;
  if old.status is distinct from 'active' then
    return new;
  end if;
  if new.status not in ('sold', 'hidden', 'expired') then
    return new;
  end if;

  -- Избранным — про продажу и снятие; про истечение срока не пишем.
  if new.status <> 'expired' then
    insert into public.notifications (user_id, kind, title, body, listing_id, data)
    select f.user_id,
           'favorite_status',
           case new.status
             when 'sold' then 'Объявление продано'
             else 'Объявление снято с публикации'
           end,
           new.title,
           new.id,
           jsonb_build_object('status', new.status, 'listing_id', new.id)
    from public.favorites f
    where f.listing_id = new.id
      and f.user_id is distinct from new.user_id;
  end if;

  if new.status = 'expired' then
    insert into public.notifications (user_id, kind, title, body, listing_id, data)
    values (
      new.user_id,
      'expired',
      'Срок объявления истёк',
      new.title || '. Продлите его в разделе «Объявления», чтобы оно снова было в поиске.',
      new.id,
      jsonb_build_object('listing_id', new.id)
    );
  end if;
  return new;
end;
$$;

-- 2. Напоминание за 3 дня: один раз на пару «пользователь + объявление».
create or replace function public.notify_expiring_favorites()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  n integer;
begin
  insert into public.notifications (user_id, kind, title, body, listing_id, data)
  select f.user_id,
         'favorite_status',
         'Срок объявления осталось 3 дня',
         l.title || ' — ' || l.price::text || ' ' || coalesce(l.currency, '') ||
           '. Срок объявления осталось 3 дня, успейте приобрести.',
         l.id,
         jsonb_build_object('status', 'active', 'listing_id', l.id, 'reminder', '3d')
  from public.listings l
  join public.favorites f on f.listing_id = l.id
  where l.status = 'active'
    and l.expires_at is not null
    and l.expires_at > now()
    and l.expires_at <= now() + interval '3 days'
    and f.user_id is distinct from l.user_id
    and not exists (
      select 1 from public.notifications x
      where x.user_id = f.user_id
        and x.listing_id = l.id
        and x.data->>'reminder' = '3d'
    );
  get diagnostics n = row_count;
  return n;
end;
$$;

revoke all on function public.notify_expiring_favorites() from public, anon, authenticated;

-- Каждый час (как и истечение срока). Нужен pg_cron.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('notify-expiring-favorites', '5 * * * *', 'select public.notify_expiring_favorites()');
  end if;
end $$;
