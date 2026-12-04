-- =====================================================================
--  CoachUp · Base de dados (Supabase / PostgreSQL)
--  Colar tudo no Supabase → SQL Editor → Run. Pode correr-se só uma vez.
--  Segurança: cada tabela tem Row Level Security (RLS) ligada.
--  Dados de saúde ficam numa tabela à parte, visível só ao próprio
--  cliente e aos profissionais com quem ele tem uma marcação aceite.
-- =====================================================================

create extension if not exists "pgcrypto";

-- ---------- Tipos ----------
create type user_role       as enum ('client', 'pro', 'staff');
create type gender_t        as enum ('mulher', 'homem', 'nr');
create type verif_status    as enum ('pendente', 'verificado', 'rejeitado', 'sem_documentos');
create type modality_t      as enum ('presencial', 'online', 'ambos');
create type booking_status  as enum ('pendente', 'aceite', 'recusada', 'cancelada', 'concluida');
create type report_status   as enum ('aberta', 'resolvida', 'arquivada');

-- ---------- Perfis (1 por conta do Supabase Auth) ----------
create table profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  role          user_role not null default 'client',
  name          text not null check (char_length(name) between 2 and 80),
  avatar_url    text,
  gender        gender_t default 'nr',
  city          text,
  women_only    boolean not null default false,       -- "treinar só com PTs mulheres"
  pt_gender_pref text check (pt_gender_pref in ('mulher', 'homem', 'indiferente')),
  goals         text[] not null default '{}',
  level         text,
  status        text not null default 'ativo' check (status in ('ativo', 'suspenso')),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

-- ---------- Dados de saúde do cliente (RGPD: categoria especial) ----------
create table client_health (
  user_id         uuid primary key references profiles(id) on delete cascade,
  consent         boolean not null default false,       -- consentimento explícito
  consent_at      timestamptz,
  share_only_after_accept boolean not null default true,
  health_answer   text check (health_answer in ('sim', 'nao', 'nr')),
  conditions      text[] not null default '{}',
  conditions_note text check (char_length(conditions_note) <= 500),
  meds            text check (meds in ('sim', 'nao', 'nr')),
  meds_note       text check (char_length(meds_note) <= 300),
  age             int  check (age between 14 and 100),
  height_cm       numeric(5,1) check (height_cm between 100 and 230),
  weight_kg       numeric(5,1) check (weight_kg between 30 and 300),
  waist_cm        numeric(5,1) check (waist_cm between 40 and 200),
  updated_at      timestamptz not null default now()
);

-- ---------- Profissionais ----------
create table pros (
  user_id        uuid primary key references profiles(id) on delete cascade,
  profession     text not null,            -- PT, nutricionista, fisioterapeuta…
  headline       text,
  bio            text check (char_length(bio) <= 2000),
  city           text,
  zone           text,
  lat            double precision,
  lon            double precision,
  gym            text,
  years_exp      int not null default 0,
  specialties    text[] not null default '{}',
  modalities     text[] not null default '{presencial}',
  certifications text[] not null default '{}',
  published      boolean not null default false,
  verification_status verif_status not null default 'sem_documentos',
  verification_note   text,
  -- Compatibilidade (obrigatória antes de aparecer nas pesquisas)
  compat_done        boolean not null default false,
  compat_client_genders text[] not null default '{}',
  compat_age_bands   text[] not null default '{}',
  compat_goals       text[] not null default '{}',
  compat_conditions  text[] not null default '{}',
  compat_assessment  text,
  compat_meds_policy text,
  license_number     text,
  compat_at          timestamptz,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create table pro_documents (
  id         uuid primary key default gen_random_uuid(),
  pro_id     uuid not null references pros(user_id) on delete cascade,
  kind       text not null,                -- cédula, certificado…
  file_path  text not null,                -- caminho no Storage (bucket privado)
  created_at timestamptz not null default now()
);

-- ---------- Serviços ----------
create table services (
  id           uuid primary key default gen_random_uuid(),
  pro_id       uuid not null references pros(user_id) on delete cascade,
  type         text not null,                       -- sessao, pack, mensal…
  title        text not null,
  description  text,
  modality     modality_t not null default 'presencial',
  duration_min int,
  price_cents  int not null check (price_cents >= 0),
  sessions     int not null default 1,
  active       boolean not null default true,
  created_at   timestamptz not null default now()
);

-- ---------- Marcações ----------
create table bookings (
  id            uuid primary key default gen_random_uuid(),
  client_id     uuid not null references profiles(id) on delete cascade,
  pro_id        uuid not null references pros(user_id) on delete cascade,
  service_id    uuid references services(id) on delete set null,
  service_title text not null,
  starts_at     timestamptz not null,
  duration_min  int not null default 60,
  modality      text not null check (modality in ('presencial', 'online')),
  place         text,
  address       text check (char_length(address) <= 140),
  video_link    text,
  notes         text check (char_length(notes) <= 600),
  status        booking_status not null default 'pendente',
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

-- ---------- Mensagens ----------
create table conversations (
  id           uuid primary key default gen_random_uuid(),
  participants uuid[] not null check (array_length(participants, 1) = 2),
  last_at      timestamptz not null default now(),
  created_at   timestamptz not null default now()
);
create table messages (
  id         uuid primary key default gen_random_uuid(),
  conv_id    uuid not null references conversations(id) on delete cascade,
  sender_id  uuid not null references profiles(id) on delete cascade,
  text       text not null check (char_length(text) between 1 and 2000),
  read_by    uuid[] not null default '{}',
  created_at timestamptz not null default now()
);

-- ---------- Avaliações, favoritos, notificações ----------
create table reviews (
  id         uuid primary key default gen_random_uuid(),
  booking_id uuid unique references bookings(id) on delete set null,
  pro_id     uuid not null references pros(user_id) on delete cascade,
  client_id  uuid not null references profiles(id) on delete cascade,
  rating     int not null check (rating between 1 and 5),
  text       text check (char_length(text) <= 1000),
  reply      text check (char_length(reply) <= 1000),
  created_at timestamptz not null default now()
);
create table favorites (
  user_id    uuid not null references profiles(id) on delete cascade,
  pro_id     uuid not null references pros(user_id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, pro_id)
);
create table notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references profiles(id) on delete cascade,
  text       text not null,
  link       text,
  icon       text,
  read       boolean not null default false,
  created_at timestamptz not null default now()
);

-- ---------- Comunidade, denúncias, patrocínios ----------
create table posts (
  id         uuid primary key default gen_random_uuid(),
  author_id  uuid not null references profiles(id) on delete cascade,
  type       text not null,
  text       text check (char_length(text) <= 1500),
  media      text[] not null default '{}',
  created_at timestamptz not null default now()
);
create table reports (
  id          uuid primary key default gen_random_uuid(),
  target_type text not null,
  target_id   text not null,
  owner_id    uuid references profiles(id) on delete set null,
  reporter_id uuid not null references profiles(id) on delete cascade,
  reason      text not null,
  text        text check (char_length(text) <= 500),
  status      report_status not null default 'aberta',
  created_at  timestamptz not null default now()
);
create table sponsors (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  image_url  text,
  link       text check (link ~ '^https://'),
  placement  text not null default 'home',
  active     boolean not null default true,
  views      int not null default 0,
  clicks     int not null default 0,
  created_at timestamptz not null default now()
);

-- ---------- Registo de ações da administração ----------
create table audit_log (
  id         bigint generated always as identity primary key,
  actor_id   uuid references profiles(id) on delete set null,
  action     text not null,
  target     text,
  detail     text,
  created_at timestamptz not null default now()
);

-- ---------- Índices ----------
create index on pros (published, verification_status);
create index on pros (city);
create index on services (pro_id) where active;
create index on bookings (client_id, starts_at);
create index on bookings (pro_id, starts_at);
create index on messages (conv_id, created_at);
create index on notifications (user_id, read);
create index on reviews (pro_id);
create index on conversations using gin (participants);

-- ---------- Funções auxiliares ----------
create or replace function is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'staff');
$$;

-- O PT só vê dados de saúde de clientes com marcação aceite/concluída com ele
create or replace function pro_can_see_health(client uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from bookings b
    join client_health h on h.user_id = b.client_id
    where b.client_id = client and b.pro_id = auth.uid()
      and b.status in ('aceite', 'concluida') and h.consent
  );
$$;

-- Cria o perfil automaticamente quando alguém se regista
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, name, role)
  values (new.id,
          coalesce(nullif(new.raw_user_meta_data->>'name', ''), split_part(new.email, '@', 1)),
          case when new.raw_user_meta_data->>'role' = 'pro' then 'pro'::user_role else 'client'::user_role end);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- Impede que um utilizador se promova a administrador sozinho
-- As proteções só se aplicam a pedidos vindos da app (papéis anon/authenticated).
-- O dono, no SQL Editor do Supabase, pode sempre fazer estas alterações.
create or replace function guard_profile_role() returns trigger
language plpgsql security invoker set search_path = public as $$
begin
  if current_user in ('anon', 'authenticated') and new.role is distinct from old.role and not is_staff() then
    raise exception 'Só a administração pode mudar o tipo de conta.';
  end if;
  if current_user in ('anon', 'authenticated') and new.status is distinct from old.status and not is_staff() then
    raise exception 'Só a administração pode suspender contas.';
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger profiles_guard before update on profiles
  for each row execute function guard_profile_role();

-- O PT não pode validar o próprio perfil
create or replace function guard_pro_verification() returns trigger
language plpgsql security invoker set search_path = public as $$
begin
  if current_user in ('anon', 'authenticated') and new.verification_status is distinct from old.verification_status and not is_staff()
     and new.verification_status = 'verificado' then
    raise exception 'Só a administração pode validar um profissional.';
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger pros_guard before update on pros
  for each row execute function guard_pro_verification();

-- ---------- Row Level Security ----------
alter table profiles      enable row level security;
alter table client_health enable row level security;
alter table pros          enable row level security;
alter table pro_documents enable row level security;
alter table services      enable row level security;
alter table bookings      enable row level security;
alter table conversations enable row level security;
alter table messages      enable row level security;
alter table reviews       enable row level security;
alter table favorites     enable row level security;
alter table notifications enable row level security;
alter table posts         enable row level security;
alter table reports       enable row level security;
alter table sponsors      enable row level security;
alter table audit_log     enable row level security;

-- Perfis: nomes e fotos são públicos; cada um edita o seu
create policy "perfis visíveis"      on profiles for select using (true);
create policy "editar o meu perfil"  on profiles for update using (id = auth.uid() or is_staff());

-- Saúde: o próprio, os PTs autorizados e mais ninguém (nem a administração)
create policy "ler a minha saúde"    on client_health for select using (user_id = auth.uid() or pro_can_see_health(user_id));
create policy "criar a minha saúde"  on client_health for insert with check (user_id = auth.uid());
create policy "editar a minha saúde" on client_health for update using (user_id = auth.uid());
create policy "apagar a minha saúde" on client_health for delete using (user_id = auth.uid());

-- Profissionais: público só se publicado, com compatibilidade respondida e não rejeitado
create policy "pros públicos" on pros for select
  using ((published and compat_done and verification_status <> 'rejeitado') or user_id = auth.uid() or is_staff());
create policy "criar o meu perfil pro"  on pros for insert with check (user_id = auth.uid());
create policy "editar o meu perfil pro" on pros for update using (user_id = auth.uid() or is_staff());

create policy "documentos: o próprio e a administração" on pro_documents for all
  using (pro_id = auth.uid() or is_staff()) with check (pro_id = auth.uid());

-- Serviços
create policy "serviços visíveis" on services for select using (active or pro_id = auth.uid() or is_staff());
create policy "gerir os meus serviços" on services for all using (pro_id = auth.uid()) with check (pro_id = auth.uid());

-- Marcações: só cliente e profissional envolvidos
create policy "ver as minhas marcações" on bookings for select using (auth.uid() in (client_id, pro_id) or is_staff());
create policy "marcar como cliente"     on bookings for insert with check (client_id = auth.uid() and status = 'pendente');
create policy "atualizar marcação"      on bookings for update using (auth.uid() in (client_id, pro_id));

-- Mensagens: só os participantes
create policy "as minhas conversas"  on conversations for select using (auth.uid() = any(participants));
create policy "criar conversa"       on conversations for insert with check (auth.uid() = any(participants));
create policy "atualizar conversa"   on conversations for update using (auth.uid() = any(participants));
create policy "ler mensagens" on messages for select
  using (exists (select 1 from conversations c where c.id = conv_id and auth.uid() = any(c.participants)));
create policy "enviar mensagem" on messages for insert
  with check (sender_id = auth.uid() and exists (select 1 from conversations c where c.id = conv_id and auth.uid() = any(c.participants)));
create policy "marcar como lida" on messages for update
  using (exists (select 1 from conversations c where c.id = conv_id and auth.uid() = any(c.participants)));

-- Avaliações: públicas; só quem teve uma sessão concluída avalia; o PT responde
create policy "avaliações públicas" on reviews for select using (true);
create policy "avaliar sessão concluída" on reviews for insert with check (
  client_id = auth.uid() and exists (select 1 from bookings b where b.id = booking_id and b.client_id = auth.uid() and b.pro_id = reviews.pro_id and b.status = 'concluida'));
create policy "responder ou editar avaliação" on reviews for update using (pro_id = auth.uid() or client_id = auth.uid());
create policy "moderar avaliações" on reviews for delete using (is_staff());

-- Favoritos e notificações: só o próprio
create policy "os meus favoritos" on favorites for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "as minhas notificações" on notifications for select using (user_id = auth.uid());
create policy "ler notificação"        on notifications for update using (user_id = auth.uid());

-- Comunidade
create policy "publicações visíveis" on posts for select using (true);
create policy "publicar"             on posts for insert with check (author_id = auth.uid());
create policy "apagar a minha publicação" on posts for delete using (author_id = auth.uid() or is_staff());

-- Denúncias: qualquer conta denuncia; só a administração vê e trata
create policy "denunciar"           on reports for insert with check (reporter_id = auth.uid());
create policy "administração vê"    on reports for select using (is_staff());
create policy "administração trata" on reports for update using (is_staff());

-- Patrocínios: ativos são públicos; só a administração gere
create policy "patrocínios ativos" on sponsors for select using (active or is_staff());
create policy "gerir patrocínios"  on sponsors for all using (is_staff()) with check (is_staff());

-- Registo da administração
create policy "registo: administração" on audit_log for select using (is_staff());
create policy "registo: escrever"      on audit_log for insert with check (is_staff() and actor_id = auth.uid());

-- ---------- Ficheiros (Storage) ----------
insert into storage.buckets (id, name, public) values ('avatars', 'avatars', true) on conflict do nothing;
insert into storage.buckets (id, name, public) values ('pro-docs', 'pro-docs', false) on conflict do nothing;

create policy "fotos públicas"   on storage.objects for select using (bucket_id = 'avatars');
create policy "carregar a minha foto" on storage.objects for insert
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "documentos: dono e administração" on storage.objects for select
  using (bucket_id = 'pro-docs' and ((storage.foldername(name))[1] = auth.uid()::text or is_staff()));
create policy "carregar documentos" on storage.objects for insert
  with check (bucket_id = 'pro-docs' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- Mensagens em tempo real ----------
alter publication supabase_realtime add table messages, notifications;

-- Para tornar a tua conta administradora (depois de te registares no site):
--   update profiles set role = 'staff' where id = (select id from auth.users where email = 'O_TEU_EMAIL');
-- (corre isto aqui no SQL Editor; a app não deixa ninguém fazê-lo sozinho)
