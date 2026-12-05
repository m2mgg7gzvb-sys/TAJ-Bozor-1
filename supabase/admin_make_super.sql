-- Сделать администратора главным (суперадмин). Только главный администратор может это сделать.
-- Обратно из приложения не снимается: это делается вручную в базе.
create or replace function public.admin_make_super_admin(p_user uuid)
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
  if tgt.is_super_admin then return; end if;

  update public.profiles set is_super_admin = true, is_admin = true where id = p_user;

  insert into public.admin_log (admin_id, action, note, to_value)
  values (auth.uid(), 'super_admin_granted', tgt.public_id, 'super');
end $$;

revoke all on function public.admin_make_super_admin(uuid) from public, anon;
grant execute on function public.admin_make_super_admin(uuid) to authenticated;
