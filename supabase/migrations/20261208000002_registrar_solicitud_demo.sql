-- Solicitudes de demo desde la web sin clave secreta.
--
-- La web (función de Vercel / Worker) guarda con la clave pública (anon) a
-- través de esta función. La tabla sigue cerrada para anon: solo se puede
-- insertar una fila validada, nunca leer ni cambiar otras.

create or replace function public.registrar_solicitud_demo(
  p_negocio text,
  p_contacto text,
  p_whatsapp text,
  p_sucursales text
)
returns boolean
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_negocio text := left(btrim(coalesce(p_negocio, '')), 120);
  v_contacto text := left(btrim(coalesce(p_contacto, '')), 120);
  v_whatsapp text := left(btrim(coalesce(p_whatsapp, '')), 40);
  v_sucursales text := left(btrim(coalesce(p_sucursales, '')), 40);
begin
  if v_negocio = '' or v_contacto = '' or v_whatsapp = '' then
    raise exception 'Faltan datos de la solicitud' using errcode = '22023';
  end if;

  -- Evita duplicados por doble envío o abuso: mismo WhatsApp en los últimos 10 minutos.
  if exists (
    select 1 from solicitud_demo
     where whatsapp = v_whatsapp
       and creado_at > now() - interval '10 minutes'
  ) then
    return false;
  end if;

  -- Freno global: como máximo 30 solicitudes por hora.
  if (select count(*) from solicitud_demo where creado_at > now() - interval '1 hour') >= 30 then
    return false;
  end if;

  insert into solicitud_demo (negocio, contacto, whatsapp, sucursales, origen)
  values (v_negocio, v_contacto, v_whatsapp, nullif(v_sucursales, ''), 'web');
  return true;
end;
$$;

revoke all on function public.registrar_solicitud_demo(text, text, text, text) from public;
grant execute on function public.registrar_solicitud_demo(text, text, text, text) to anon, authenticated;
