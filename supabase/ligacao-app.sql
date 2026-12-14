-- =====================================================================
-- CoachUp · ligação da aplicação ao Supabase (instalado no projeto pkbrquwuxwdaowhxurgw)
-- Corre este ficheiro uma vez no SQL Editor (New query → colar → Run).
-- Pode ser corrido mais do que uma vez: não apaga dados.
--
-- A aplicação guarda cada registo (conta, perfil, serviço, marcação,
-- mensagem…) como uma linha desta tabela. As regras de segurança (RLS)
-- decidem, linha a linha, quem pode ver e alterar:
--   • public  = true  → qualquer visitante pode ver (perfis, serviços…)
--   • members         → as contas que podem ver e alterar a linha
--   • administração   → vê e altera tudo
-- Dados privados (email, saúde, preferências, documentos, marcações,
-- mensagens, notificações) nunca são públicos.
-- =====================================================================

create table if not exists public.app_rows (
  tbl        text        not null,
  id         text        not null,
  data       jsonb       not null default '{}'::jsonb,
  public     boolean     not null default false,
  members    text[]      not null default '{}',
  updated_at timestamptz not null default now(),
  primary key (tbl, id)
);
create index if not exists app_rows_members_idx on public.app_rows using gin (members);
alter table public.app_rows enable row level security;

create schema if not exists app_private;
grant usage on schema app_private to anon, authenticated;

-- Contas de administração do grupo (podem criar a sua conta de administração).
create or replace function app_private.owner_emails() returns text[]
language sql immutable set search_path = '' as $$ select array['varimahe@umaia.pt']::text[] $$;

-- Quem é administração: conta ativa com o campo "staff" preenchido.
create or replace function app_private.is_staff() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.app_rows
    where tbl = 'users' and id = (select auth.uid())::text
      and coalesce(data->>'staff', '') not in ('', 'null')
      and coalesce(data->>'status', 'ativo') = 'ativo');
$$;
revoke all on function app_private.is_staff() from public;
grant execute on function app_private.is_staff() to anon, authenticated;

-- Ninguém se pode promover a administrador, reativar a própria conta suspensa
-- ou dar a si próprio o selo de verificado (só para pedidos da aplicação).
create or replace function app_private.guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  owner_ok boolean;
begin
  new.updated_at := now();
  -- security definer: o papel de quem fez o pedido está em "role"
  if coalesce(current_setting('role', true), '') not in ('anon', 'authenticated') or app_private.is_staff() then
    return new;
  end if;
  if new.tbl = 'users' then
    select exists (select 1 from auth.users a where a.id::text = new.id and lower(a.email) = any(app_private.owner_emails()))
      into owner_ok;
    if not owner_ok then
      if tg_op = 'INSERT' then
        new.data := new.data || jsonb_build_object('staff', null, 'status', 'ativo');
        if new.data->>'role' = 'staff' then new.data := new.data || '{"role":"client"}'::jsonb; end if;
      else
        new.data := new.data || jsonb_build_object('staff', old.data->'staff', 'status', old.data->'status', 'role', old.data->'role');
      end if;
    end if;
  elsif new.tbl = 'pros' then
    if tg_op = 'INSERT' then
      new.data := new.data || '{"verified":false}'::jsonb;
      if new.data->>'verificationStatus' in ('verificado', 'rejeitado') then
        new.data := new.data || '{"verificationStatus":"pendente"}'::jsonb;
      end if;
    else
      new.data := new.data || jsonb_build_object(
        'verified', old.data->'verified',
        'verificationNote', old.data->'verificationNote',
        'featuredUntil', old.data->'featuredUntil');
      if new.data->>'verificationStatus' in ('verificado', 'rejeitado')
         and new.data->>'verificationStatus' is distinct from old.data->>'verificationStatus' then
        new.data := new.data || jsonb_build_object('verificationStatus', old.data->'verificationStatus');
      end if;
    end if;
  end if;
  return new;
end $$;
revoke all on function app_private.guard() from public, anon, authenticated;

drop trigger if exists app_rows_guard on public.app_rows;
create trigger app_rows_guard before insert or update on public.app_rows
  for each row execute function app_private.guard();

-- ---------- Regras de acesso ----------
drop policy if exists "app: ler" on public.app_rows;
drop policy if exists "app: criar" on public.app_rows;
drop policy if exists "app: alterar" on public.app_rows;
drop policy if exists "app: apagar" on public.app_rows;

create policy "app: ler" on public.app_rows for select
  using (public or (select auth.uid())::text = any(members) or app_private.is_staff());
create policy "app: criar" on public.app_rows for insert to authenticated
  with check (app_private.is_staff() or tbl = 'profileViews' or (
    (select auth.uid())::text = any(members) and tbl not in ('settings', 'sponsors', 'audit')
    and (tbl not in ('users', 'users_private', 'pros', 'pro_docs') or id = (select auth.uid())::text)));
create policy "app: alterar" on public.app_rows for update to authenticated
  using (app_private.is_staff() or tbl = 'profileViews' or (select auth.uid())::text = any(members))
  with check (app_private.is_staff() or tbl = 'profileViews' or (
    (select auth.uid())::text = any(members) and tbl not in ('settings', 'sponsors', 'audit')
    and (tbl not in ('users', 'users_private', 'pros', 'pro_docs') or id = (select auth.uid())::text)));
create policy "app: apagar" on public.app_rows for delete to authenticated
  using (app_private.is_staff() or ((select auth.uid())::text = any(members) and tbl not in ('settings', 'sponsors', 'audit')));

grant select on public.app_rows to anon, authenticated;
grant insert, update, delete on public.app_rows to authenticated;
