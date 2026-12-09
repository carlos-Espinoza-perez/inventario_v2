-- =============================================================================
-- Consola admin de plataforma (inventario.cespinoza.dev/admin)
-- Fase A: lectura de todas las empresas para administradores de plataforma.
-- Fase C: solicitudes de demo de la web comercial.
--
-- Todo es aditivo: las políticas nuevas se suman (OR) a las de get_mi_empresa_id(),
-- así que la app no cambia su comportamiento. Nada de esto toca sync ni Drift.
-- Análisis: cespinoza-dev/analisis-consola-admin.md
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Administradores de plataforma
-- -----------------------------------------------------------------------------
create table if not exists public.admin_plataforma (
  user_id   uuid primary key references auth.users (id) on delete cascade,
  creado_at timestamptz not null default now()
);

-- Sin políticas: solo la leen las funciones SECURITY DEFINER de abajo.
alter table public.admin_plataforma enable row level security;
revoke all on table public.admin_plataforma from anon, authenticated;

create or replace function public.es_admin_plataforma()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (select 1 from public.admin_plataforma where user_id = auth.uid());
$$;

revoke execute on function public.es_admin_plataforma() from public, anon;
grant execute on function public.es_admin_plataforma() to authenticated;

-- Corta cualquier función de la consola si quien llama no es administrador.
create or replace function public.consola_exigir_admin()
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.es_admin_plataforma() then
    raise exception 'Acceso solo para administradores de plataforma'
      using errcode = '42501';
  end if;
end;
$$;

revoke execute on function public.consola_exigir_admin() from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- 2. Lectura para administradores (se suma a las políticas actuales)
--    (select ...) hace que Postgres evalúe la función una sola vez por consulta.
-- -----------------------------------------------------------------------------
create policy admin_lee_empresa on public.empresa
  for select to authenticated using ((select public.es_admin_plataforma()));

create policy admin_lee_usuario on public.usuario
  for select to authenticated using ((select public.es_admin_plataforma()));

create policy admin_lee_rol on public.rol
  for select to authenticated using ((select public.es_admin_plataforma()));

create policy admin_lee_bodega on public.bodega
  for select to authenticated using ((select public.es_admin_plataforma()));

create policy admin_lee_debug_logs on public.debug_logs
  for select to authenticated using ((select public.es_admin_plataforma()));

-- -----------------------------------------------------------------------------
-- 3. Índices para las consultas de la consola sobre debug_logs
-- -----------------------------------------------------------------------------
create index if not exists debug_logs_created_at
  on public.debug_logs (created_at desc);
create index if not exists debug_logs_empresa_created
  on public.debug_logs (empresa_id, created_at desc);
create index if not exists debug_logs_action_created
  on public.debug_logs (action, created_at desc);
create index if not exists debug_logs_errores
  on public.debug_logs (created_at desc)
  where level in ('error', 'critical');

-- Clave con la que se agrupan los errores: el código si existe; si no, módulo:acción.
create or replace function public.consola_clave_error(p_error_code text, p_module text, p_action text)
returns text
language sql
immutable
as $$
  select coalesce(nullif(p_error_code, ''), coalesce(p_module, 'app') || ':' || coalesce(p_action, 'error'));
$$;

-- -----------------------------------------------------------------------------
-- 4. Funciones de lectura de la consola
-- -----------------------------------------------------------------------------

-- Empresas con sus números. p_empresa_id = null devuelve todas.
create or replace function public.consola_empresas(p_empresa_id uuid default null)
returns table (
  id uuid,
  nombre text,
  nombre_comercial text,
  ruc text,
  activa boolean,
  fecha_registro timestamptz,
  dueno_nombre text,
  dueno_correo text,
  usuarios int,
  bodegas int,
  equipos int,
  ultimo_sync timestamptz,
  ultima_actividad timestamptz,
  errores_7d int,
  ventas_30d int,
  monto_30d numeric
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.consola_exigir_admin();

  return query
  select
    e.id,
    e.nombre,
    e.nombre_comercial,
    e.ruc,
    coalesce(e.estado, true) and e.fecha_eliminacion is null,
    e.fecha_registro,
    d.nombre_completo,
    d.correo,
    (select count(*)::int from usuario u
      where u.empresa_id = e.id and u.fecha_eliminacion is null and coalesce(u.estado, true)),
    (select count(*)::int from bodega b
      where b.empresa_id = e.id and b.fecha_eliminacion is null and coalesce(b.estado, true)),
    (select count(distinct (l.user_id, l.device_model))::int from debug_logs l
      where l.empresa_id = e.id and l.device_model is not null and l.user_id is not null
        and l.created_at > now() - interval '30 days'),
    (select max(l.created_at) from debug_logs l
      where l.empresa_id = e.id and l.action = 'full_sync_success'),
    (select max(l.created_at) from debug_logs l where l.empresa_id = e.id),
    (select count(*)::int from debug_logs l
      where l.empresa_id = e.id and l.level in ('error', 'critical')
        and l.created_at > now() - interval '7 days'),
    (select count(*)::int from venta_producto v
      where v.empresa_id = e.id and v.fecha_eliminacion is null
        and v.fecha_venta > now() - interval '30 days'),
    (select coalesce(sum(v.total_venta), 0) from venta_producto v
      where v.empresa_id = e.id and v.fecha_eliminacion is null
        and v.fecha_venta > now() - interval '30 days')
  from empresa e
  left join usuario d on d.id = e.usuario_registro_id
  where p_empresa_id is null or e.id = p_empresa_id
  order by e.fecha_registro desc nulls last;
end;
$$;

-- Equipos vistos en los registros: uno por (usuario, modelo), con su último estado.
-- Es la vista previa a la tabla `dispositivo` (fase B).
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
    left join usuario u on u.id = l.user_id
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

-- Errores agrupados desde p_desde. p_empresa_id filtra por empresa.
create or replace function public.consola_errores(
  p_desde timestamptz default now() - interval '7 days',
  p_empresa_id uuid default null
)
returns table (
  clave text,
  error_code text,
  module text,
  action text,
  mensaje text,
  ocurrencias int,
  abiertos int,
  empresas text[],
  versiones text[],
  primera_vez timestamptz,
  ultima_vez timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.consola_exigir_admin();

  return query
  select
    public.consola_clave_error(l.error_code, l.module, l.action),
    max(l.error_code),
    max(l.module),
    max(l.action),
    (array_agg(l.message order by l.created_at desc))[1],
    count(*)::int,
    count(*) filter (where not l.resolved)::int,
    coalesce(array_agg(distinct e.nombre) filter (where e.nombre is not null), '{}'),
    coalesce(array_agg(distinct l.app_version_name) filter (where l.app_version_name is not null), '{}'),
    min(l.created_at),
    max(l.created_at)
  from debug_logs l
  left join empresa e on e.id = l.empresa_id
  where l.level in ('error', 'critical')
    and l.created_at >= p_desde
    and (p_empresa_id is null or l.empresa_id = p_empresa_id)
  group by 1
  order by max(l.created_at) desc;
end;
$$;

-- Últimas ocurrencias de un error, con contexto.
create or replace function public.consola_error_detalle(p_clave text, p_limite int default 20)
returns table (
  id uuid,
  created_at timestamptz,
  level text,
  message text,
  screen text,
  empresa_nombre text,
  usuario_nombre text,
  device_model text,
  android_version text,
  app_version_name text,
  is_online boolean,
  metadata_json jsonb,
  resolved boolean
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  perform public.consola_exigir_admin();

  return query
  select l.id, l.created_at, l.level, l.message, l.screen, e.nombre, u.nombre_completo,
         l.device_model, l.android_version, l.app_version_name, l.is_online,
         l.metadata_json, l.resolved
  from debug_logs l
  left join empresa e on e.id = l.empresa_id
  left join usuario u on u.id = l.user_id
  where l.level in ('error', 'critical')
    and public.consola_clave_error(l.error_code, l.module, l.action) = p_clave
  order by l.created_at desc
  limit least(greatest(p_limite, 1), 100);
end;
$$;

-- Marca como resueltos los registros abiertos de un error. Si vuelve a pasar,
-- la fila nueva nace sin resolver y el error reaparece en la consola.
create or replace function public.consola_resolver_error(p_clave text)
returns int
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_filas int;
begin
  perform public.consola_exigir_admin();

  update debug_logs
     set resolved = true, resolved_at = now()
   where not resolved
     and level in ('error', 'critical')
     and public.consola_clave_error(error_code, module, action) = p_clave;

  get diagnostics v_filas = row_count;
  return v_filas;
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Fase C: solicitudes de demo
--    La web las inserta desde su servidor con la service_role (sin política de insert).
-- -----------------------------------------------------------------------------
create table if not exists public.solicitud_demo (
  id             uuid primary key default gen_random_uuid(),
  negocio        text not null,
  contacto       text not null,
  whatsapp       text not null,
  sucursales     text,
  ciudad         text,
  mensaje        text,
  origen         text not null default 'web',
  estado         text not null default 'nueva'
                 check (estado in ('nueva', 'contactada', 'demo_agendada', 'convertida', 'descartada')),
  demo_at        timestamptz,
  notas          text,
  creado_at      timestamptz not null default now(),
  actualizado_at timestamptz not null default now()
);

create index if not exists solicitud_demo_estado_creado
  on public.solicitud_demo (estado, creado_at desc);

alter table public.solicitud_demo enable row level security;
revoke all on table public.solicitud_demo from anon;

create policy admin_lee_solicitud_demo on public.solicitud_demo
  for select to authenticated using ((select public.es_admin_plataforma()));

create policy admin_actualiza_solicitud_demo on public.solicitud_demo
  for update to authenticated
  using ((select public.es_admin_plataforma()))
  with check ((select public.es_admin_plataforma()));

create or replace function public.solicitud_demo_touch()
returns trigger
language plpgsql
as $$
begin
  new.actualizado_at := now();
  return new;
end;
$$;

drop trigger if exists solicitud_demo_touch on public.solicitud_demo;
create trigger solicitud_demo_touch
  before update on public.solicitud_demo
  for each row execute function public.solicitud_demo_touch();

-- -----------------------------------------------------------------------------
-- 6. Resumen (usa todo lo anterior)
-- -----------------------------------------------------------------------------
create or replace function public.consola_resumen()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  perform public.consola_exigir_admin();

  select jsonb_build_object(
    'empresas_total', (select count(*) from empresa
                        where fecha_eliminacion is null and coalesce(estado, true)),
    'empresas_nuevas_30d', (select count(*) from empresa
                        where fecha_eliminacion is null and fecha_registro > now() - interval '30 days'),
    'empresas_activas_24h', (select count(distinct empresa_id) from debug_logs
                        where empresa_id is not null and created_at > now() - interval '24 hours'),
    'equipos_activos_24h', (select count(distinct (user_id, device_model)) from debug_logs
                        where device_model is not null and user_id is not null
                          and created_at > now() - interval '24 hours'),
    'equipos_30d', (select count(distinct (user_id, device_model)) from debug_logs
                        where device_model is not null and user_id is not null
                          and created_at > now() - interval '30 days'),
    'sync_ok_24h', (select count(*) from debug_logs
                        where action = 'full_sync_success' and created_at > now() - interval '24 hours'),
    'sync_error_24h', (select count(*) from debug_logs
                        where action = 'full_sync_error' and created_at > now() - interval '24 hours'),
    'errores_24h', (select count(*) from debug_logs
                        where level in ('error', 'critical') and created_at > now() - interval '24 hours'),
    'errores_empresas_24h', (select count(distinct empresa_id) from debug_logs
                        where level in ('error', 'critical') and created_at > now() - interval '24 hours'),
    'solicitudes_nuevas', (select count(*) from solicitud_demo where estado = 'nueva'),
    'solicitud_mas_antigua', (select min(creado_at) from solicitud_demo where estado = 'nueva'),
    -- Empresas que se registraron hace más de 48 h y no sincronizan desde hace 48 h.
    'empresas_sin_sync', coalesce((
      select jsonb_agg(x order by x.ultimo_sync nulls first)
      from (
        select e.id, e.nombre,
               (select max(l.created_at) from debug_logs l
                 where l.empresa_id = e.id and l.action = 'full_sync_success') as ultimo_sync
        from empresa e
        where e.fecha_eliminacion is null and coalesce(e.estado, true)
          and coalesce(e.fecha_registro, now()) < now() - interval '48 hours'
      ) x
      where x.ultimo_sync is null or x.ultimo_sync < now() - interval '48 hours'
    ), '[]'::jsonb),
    -- Errores con registros abiertos en los últimos 7 días, los más repetidos primero.
    'errores_abiertos', coalesce((
      select jsonb_agg(x order by x.abiertos desc)
      from (
        select public.consola_clave_error(error_code, module, action) as clave,
               count(*) filter (where not resolved) as abiertos,
               count(distinct empresa_id) as empresas,
               max(created_at) as ultima_vez
        from debug_logs
        where level in ('error', 'critical') and created_at > now() - interval '7 days'
        group by 1
        having count(*) filter (where not resolved) > 0
        order by 2 desc
        limit 5
      ) x
    ), '[]'::jsonb),
    -- Actividad reciente: registros de empresas, inicios de sesión, fallos de sync y demos.
    'actividad', coalesce((
      select jsonb_agg(x order by x.fecha desc)
      from (
        (select l.created_at as fecha, l.action as tipo, e.nombre as empresa,
                u.nombre_completo as usuario, l.device_model as detalle
           from debug_logs l
           left join empresa e on e.id = l.empresa_id
           left join usuario u on u.id = l.user_id
          where l.action in ('register_success', 'login_success', 'full_sync_error', 'logout')
          order by l.created_at desc
          limit 10)
        union all
        (select s.creado_at, 'solicitud_demo', s.negocio, s.contacto, s.sucursales
           from solicitud_demo s
          order by s.creado_at desc
          limit 5)
        order by 1 desc
        limit 10
      ) x
    ), '[]'::jsonb)
  ) into v;

  return v;
end;
$$;

-- -----------------------------------------------------------------------------
-- 7. Permisos de ejecución: solo usuarios con sesión; cada función valida admin.
-- -----------------------------------------------------------------------------
revoke execute on function public.consola_empresas(uuid)                  from public, anon;
revoke execute on function public.consola_equipos(uuid)                   from public, anon;
revoke execute on function public.consola_errores(timestamptz, uuid)      from public, anon;
revoke execute on function public.consola_error_detalle(text, int)        from public, anon;
revoke execute on function public.consola_resolver_error(text)            from public, anon;
revoke execute on function public.consola_resumen()                       from public, anon;

grant execute on function public.consola_empresas(uuid)                   to authenticated;
grant execute on function public.consola_equipos(uuid)                    to authenticated;
grant execute on function public.consola_errores(timestamptz, uuid)       to authenticated;
grant execute on function public.consola_error_detalle(text, int)         to authenticated;
grant execute on function public.consola_resolver_error(text)             to authenticated;
grant execute on function public.consola_resumen()                        to authenticated;

-- -----------------------------------------------------------------------------
-- Alta del administrador (se corre a mano, una vez, con el correo real):
--   insert into public.admin_plataforma (user_id)
--   select id from auth.users where email = '<correo del administrador>';
-- -----------------------------------------------------------------------------
