-- PROPUESTA (ver README.md de esta carpeta). Probar en staging antes de aplicar.

-- 1) Función para que cada usuario lea SOLO su credencial offline.
create or replace function public.mi_credencial_offline()
returns table (password_hash text, pin_offline text)
language sql
security definer
set search_path = public
stable
as $$
  select u.password_hash, u.pin_offline
  from public.usuario u
  where u.id = auth.uid() and u.estado = true;
$$;

revoke all on function public.mi_credencial_offline() from public, anon;
grant execute on function public.mi_credencial_offline() to authenticated;

-- 2) Permiso por columna: todas menos las credenciales.
do $$
declare
  cols text;
begin
  select string_agg(quote_ident(column_name), ', ' order by ordinal_position)
    into cols
  from information_schema.columns
  where table_schema = 'public'
    and table_name = 'usuario'
    and column_name not in ('password_hash', 'pin_offline');

  execute 'revoke select on public.usuario from authenticated, anon';
  execute format('grant select (%s) on public.usuario to authenticated', cols);
end $$;

-- Las Edge Functions usan service_role y no se ven afectadas.
-- Reversa:  grant select on public.usuario to authenticated;
