-- =====================================================================
-- CoachUp · tabelas relacionais (instalado no projeto pkbrquwuxwdaowhxurgw)
-- Correr depois de ligacao-app.sql e fotos.sql.
--
-- A app guarda tudo em app_rows (com regras de acesso por linha). Estas
-- tabelas, com colunas, chaves e ligações entre si, são preenchidas
-- automaticamente sempre que a app guarda alguma coisa (trigger
-- app_rows_sync). Servem para consultar os dados no Table Editor.
--
--   contas ─┬─ profissionais ─┬─ servicos
--           │                 ├─ fotografias (perfil, capa, galeria)
--           │                 ├─ documentos (certificados)
--           │                 ├─ avaliacoes
--           │                 └─ favoritos
--           ├─ marcacoes (cliente ↔ profissional)
--           ├─ notificacoes
--           ├─ publicacoes ── comentarios
--           └─ mensagens ── conversas
--   patrocinios · denuncias
--   pagina_inicial: que fotografia aparece em cada área da página inicial
--   (de um profissional registado ou da equipa) — app_private.sync_pagina_inicial()
-- =====================================================================

create or replace function app_private.img(t text) returns text language sql immutable set search_path = '' as $$
  select case when t is null or t = '' then null when t like 'data:%' then '(imagem guardada nos dados)' else t end $$;
create or replace function app_private.ts(t text) returns timestamptz language sql immutable set search_path = '' as $$
  select case when t ~ '^\d{4}-\d{2}-\d{2}' then t::timestamptz else null end $$;
create or replace function app_private.num(t text) returns numeric language sql immutable set search_path = '' as $$
  select case when t ~ '^-?\d+(\.\d+)?$' then t::numeric else null end $$;
create or replace function app_private.bool(t text) returns boolean language sql immutable set search_path = '' as $$
  select case lower(coalesce(t, '')) when 'true' then true when 'false' then false else null end $$;
create or replace function app_private.dia(t text) returns date language sql immutable set search_path = '' as $$
  select case when t ~ '^\d{4}-\d{2}-\d{2}' then left(t, 10)::date else null end $$;
create or replace function app_private.arr(j jsonb) returns text[] language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(j) = 'array' then array(select jsonb_array_elements_text(j)) else '{}'::text[] end $$;

create table if not exists public.contas (
  id text primary key, nome text not null, email text,
  tipo text not null check (tipo in ('cliente', 'profissional', 'administração')),
  administracao text, estado text not null default 'ativo', cidade text, genero text, telefone text, objetivos text[],
  fotografia text, perfil_completo boolean not null default false, exemplo boolean not null default false,
  criada_em timestamptz, ultima_entrada timestamptz);
create table if not exists public.profissionais (
  id text primary key references public.contas (id) on delete cascade,
  titulo text, profissoes text[], especialidades text[], modalidades text[], idiomas text[], biografia text, cidade text, zona text,
  ginasio text, anos_experiencia numeric, qualificacoes text, metodologia text, publicado boolean not null default false,
  verificado boolean not null default false, validacao text, area_pagina_inicial text, foto_pagina_inicial text, capa text,
  plano text, tempo_resposta text, exemplo boolean not null default false, criado_em timestamptz);
create table if not exists public.fotografias (
  id text primary key, conta_id text not null references public.contas (id) on delete cascade,
  tipo text not null, endereco text, na_pagina_inicial boolean not null default false, criada_em timestamptz);
create table if not exists public.servicos (
  id text primary key, profissional_id text not null references public.profissionais (id) on delete cascade,
  titulo text not null, descricao text, tipo text, modalidade text, duracao_min int, sessoes int, preco_eur numeric(10, 2),
  ativo boolean not null default true, criado_em timestamptz);
create table if not exists public.marcacoes (
  id text primary key, cliente_id text not null references public.contas (id) on delete cascade,
  profissional_id text not null references public.profissionais (id) on delete cascade,
  servico_id text, servico text, dia date, hora text, duracao_min int, modalidade text, local text, estado text, criada_em timestamptz);
create table if not exists public.avaliacoes (
  id text primary key, marcacao_id text, profissional_id text not null references public.profissionais (id) on delete cascade,
  cliente_id text references public.contas (id) on delete set null, estrelas int check (estrelas between 1 and 5),
  texto text, resposta text, criada_em timestamptz);
create table if not exists public.conversas (id text primary key, participantes text[] not null, ultima_mensagem timestamptz, criada_em timestamptz);
create table if not exists public.mensagens (
  id text primary key, conversa_id text not null references public.conversas (id) on delete cascade,
  remetente_id text references public.contas (id) on delete set null, texto text, enviada_em timestamptz);
create table if not exists public.notificacoes (
  id text primary key, conta_id text not null references public.contas (id) on delete cascade, texto text, lida boolean not null default false, criada_em timestamptz);
create table if not exists public.favoritos (
  id text primary key, cliente_id text not null references public.contas (id) on delete cascade,
  profissional_id text not null references public.profissionais (id) on delete cascade, criado_em timestamptz);
create table if not exists public.publicacoes (
  id text primary key, autor_id text not null references public.contas (id) on delete cascade, tipo text, texto text, imagem text, criada_em timestamptz);
create table if not exists public.comentarios (
  id text primary key, publicacao_id text not null references public.publicacoes (id) on delete cascade,
  autor_id text references public.contas (id) on delete set null, texto text, criado_em timestamptz);
create table if not exists public.documentos (
  id text primary key, profissional_id text not null references public.profissionais (id) on delete cascade, nome text, estado text, enviado_em timestamptz);
create table if not exists public.patrocinios (id text primary key, nome text, objetivo text, ativo boolean, imagem text, visualizacoes int, cliques int, criado_em timestamptz);
create table if not exists public.denuncias (
  id text primary key, denunciante_id text references public.contas (id) on delete set null, tipo_alvo text, alvo_id text, motivo text, texto text, estado text, criada_em timestamptz);

-- Só para consulta no painel do Supabase (a app usa app_rows): RLS ligado e sem acesso pela API.
do $$ declare t text; begin
  foreach t in array array['contas','profissionais','fotografias','servicos','marcacoes','avaliacoes','conversas','mensagens','notificacoes',
                           'favoritos','publicacoes','comentarios','documentos','patrocinios','denuncias'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end $$;

-- A função app_private.sync_tables() reconstrói estas tabelas a partir de app_rows e o trigger
-- app_rows_sync chama-a depois de cada alteração. O código completo está na migração
-- "coachup_tabelas_relacionais" do projeto (Database → Migrations no painel do Supabase).
