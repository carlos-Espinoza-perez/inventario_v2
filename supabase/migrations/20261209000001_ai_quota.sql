-- Cuota diaria de peticiones al asistente (la usa la Edge Function openai-proxy).
-- Aditiva: no toca tablas existentes. Aplicar ANTES de desplegar el proxy nuevo.

create table if not exists public.ai_usage (
  user_id  uuid    not null,
  day      date    not null default (now() at time zone 'utc')::date,
  requests integer not null default 0,
  primary key (user_id, day)
);

alter table public.ai_usage enable row level security;
-- Sin policies: nadie la lee ni escribe desde la app; solo la función de abajo
-- (security definer) y el rol de servicio.

create or replace function public.consume_ai_quota(p_user_id uuid, p_daily_limit integer)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_requests integer;
begin
  insert into public.ai_usage as u (user_id, day, requests)
  values (p_user_id, (now() at time zone 'utc')::date, 1)
  on conflict (user_id, day)
  do update set requests = u.requests + 1
  returning u.requests into v_requests;

  return v_requests <= p_daily_limit;
end;
$$;

-- Solo el rol de servicio (la Edge Function) puede consumir cuota.
revoke all on function public.consume_ai_quota(uuid, integer) from public, anon, authenticated;
grant execute on function public.consume_ai_quota(uuid, integer) to service_role;

-- Limpieza: se pueden borrar los conteos de más de 30 días.
-- delete from public.ai_usage where day < (now() at time zone 'utc')::date - 30;
