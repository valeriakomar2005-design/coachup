-- =====================================================================
-- CoachUp · ligação da aplicação ao Supabase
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

-- Contas de administração do grupo (podem criar a sua conta de administração).
create or replace function public.app_owner_emails() returns text[]
language sql immutable as $$ select array['varimahe@umaia.pt']::text[] $$;

-- Quem é administração: conta ativa com o campo "staff" preenchido.
-- security definer: lê a tabela sem passar pelas regras (evita recursão).
create or replace function public.app_is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.app_rows
    where tbl = 'users' and id = auth.uid()::text
      and coalesce(data->>'staff', '') not in ('', 'null')
      and coalesce(data->>'status', 'ativo') = 'ativo');
$$;

-- Ninguém se pode promover a administrador, reativar a própria conta suspensa
-- ou dar a si próprio o selo de verificado. Só se aplica a pedidos da aplicação
-- (anon/authenticated); no SQL Editor o dono do projeto pode mudar tudo.
create or replace function public.app_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  owner_ok boolean;
begin
  new.updated_at := now();
  -- (security definer: current_user é o dono da função; o papel de quem fez o pedido está em "role")
  if coalesce(current_setting('role', true), '') not in ('anon', 'authenticated') or public.app_is_staff() then
    return new;
  end if;

  if new.tbl = 'users' then
    select exists (select 1 from auth.users a where a.id::text = new.id and lower(a.email) = any(public.app_owner_emails()))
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

drop trigger if exists app_rows_guard on public.app_rows;
create trigger app_rows_guard before insert or update on public.app_rows
  for each row execute function public.app_guard();

-- ---------- Regras de acesso ----------
drop policy if exists "app: ler" on public.app_rows;
drop policy if exists "app: criar" on public.app_rows;
drop policy if exists "app: alterar" on public.app_rows;
drop policy if exists "app: apagar" on public.app_rows;

-- Ler: o que é público, o que é meu (ou partilhado comigo) e, para a administração, tudo.
create policy "app: ler" on public.app_rows for select
  using (public or auth.uid()::text = any(members) or public.app_is_staff());

-- Criar: só com sessão iniciada, como membro da linha. A conta, o perfil
-- profissional e os dados privados só podem ser os da própria pessoa.
-- Configuração, patrocínios e registo de auditoria: só a administração.
create policy "app: criar" on public.app_rows for insert to authenticated
  with check (
    public.app_is_staff()
    or (tbl = 'profileViews')
    or (
      auth.uid()::text = any(members)
      and tbl not in ('settings', 'sponsors', 'audit')
      and (tbl not in ('users', 'users_private', 'pros', 'pro_docs') or id = auth.uid()::text)
    ));

create policy "app: alterar" on public.app_rows for update to authenticated
  using (public.app_is_staff() or tbl = 'profileViews' or auth.uid()::text = any(members))
  with check (
    public.app_is_staff()
    or (tbl = 'profileViews')
    or (
      auth.uid()::text = any(members)
      and tbl not in ('settings', 'sponsors', 'audit')
      and (tbl not in ('users', 'users_private', 'pros', 'pro_docs') or id = auth.uid()::text)
    ));

create policy "app: apagar" on public.app_rows for delete to authenticated
  using (public.app_is_staff() or (auth.uid()::text = any(members) and tbl not in ('settings', 'sponsors', 'audit')));

grant select on public.app_rows to anon, authenticated;
grant insert, update, delete on public.app_rows to authenticated;
