-- Solicitudes de eliminación de cuenta (requisito de Google Play).
-- Aditiva. La cuenta no se borra sola: queda registrada la solicitud y se
-- procesa manualmente (o con una función de administración) en un plazo
-- razonable.

create table if not exists public.account_deletion_requests (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid(),
  empresa_id   uuid,
  requested_at timestamptz not null default now(),
  status       text not null default 'pending'
               check (status in ('pending', 'done', 'rejected')),
  note         text
);

create index if not exists account_deletion_requests_user_idx
  on public.account_deletion_requests (user_id);

alter table public.account_deletion_requests enable row level security;

-- Cada usuario crea y ve solo sus propias solicitudes; no puede editarlas.
drop policy if exists "adr_insert_own" on public.account_deletion_requests;
create policy "adr_insert_own" on public.account_deletion_requests
  for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending');

drop policy if exists "adr_select_own" on public.account_deletion_requests;
create policy "adr_select_own" on public.account_deletion_requests
  for select to authenticated
  using (user_id = auth.uid());
