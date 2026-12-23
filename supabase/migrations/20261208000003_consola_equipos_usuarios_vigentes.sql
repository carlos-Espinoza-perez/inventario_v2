-- consola_equipos: solo equipos de usuarios que siguen existiendo.
-- Los registros de cuentas borradas (pruebas de registro) aparecían como equipos sin usuario.

create or replace function public.consola_equipos(p_empresa_id uuid default null)
returns table (
  user_id uuid,
  usuario_nombre text,
  empresa_id uuid,
  empresa_nombre text,
  device_model text,
  android_version text,
  app_version_name text,
  app_version_code int,
  primera_vez timestamptz,
  ultima_actividad timestamptz,
  ultimo_sync timestamptz,
  ultimo_sync_ok boolean,
  errores_7d int
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.consola_exigir_admin();

  return query
  with base as (
    select l.*, coalesce(l.empresa_id, u.empresa_id) as emp_id
    from debug_logs l
    join usuario u on u.id = l.user_id
    where l.device_model is not null and l.user_id is not null
  ),
  ultimo as (
    select distinct on (b.user_id, b.device_model)
      b.user_id, b.device_model, b.android_version, b.app_version_name, b.app_version_code
    from base b
    order by b.user_id, b.device_model, b.created_at desc
  ),
  agg as (
    select
      b.user_id,
      b.device_model,
      (array_agg(b.emp_id order by b.created_at desc) filter (where b.emp_id is not null))[1] as emp_id,
      min(b.created_at) as primera_vez,
      max(b.created_at) as ultima_actividad,
      max(b.created_at) filter (where b.action in ('full_sync_success', 'full_sync_error')) as ultimo_sync,
      max(b.created_at) filter (where b.action = 'full_sync_success') as ultimo_sync_ok,
      count(*) filter (where b.level in ('error', 'critical')
                         and b.created_at > now() - interval '7 days')::int as errores_7d
    from base b
    group by b.user_id, b.device_model
  )
  select
    a.user_id,
    u.nombre_completo,
    a.emp_id,
    e.nombre,
    a.device_model,
    t.android_version,
    t.app_version_name,
    t.app_version_code,
    a.primera_vez,
    a.ultima_actividad,
    a.ultimo_sync,
    a.ultimo_sync is not null and a.ultimo_sync = a.ultimo_sync_ok,
    a.errores_7d
  from agg a
  join ultimo t on t.user_id is not distinct from a.user_id and t.device_model = a.device_model
  left join usuario u on u.id = a.user_id
  left join empresa e on e.id = a.emp_id
  where p_empresa_id is null or a.emp_id = p_empresa_id
  order by a.ultima_actividad desc;
end;
$$;
