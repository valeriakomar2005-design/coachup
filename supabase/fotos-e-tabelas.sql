-- =====================================================================
-- CoachUp · fotografias (Storage) e tabelas legíveis
-- (instalado no projeto pkbrquwuxwdaowhxurgw; correr depois de ligacao-app.sql)
-- =====================================================================

-- Espaço de ficheiros "fotos": fotografias de perfil, capas, galerias, publicações e patrocínios.
-- Público para leitura; cada conta só escreve na sua pasta (<id da conta>/...).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', true, 52428800, array['image/jpeg','image/png','image/webp','image/gif','video/mp4','video/quicktime','video/webm'])
on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "fotos: carregar na minha pasta" on storage.objects;
drop policy if exists "fotos: alterar as minhas" on storage.objects;
drop policy if exists "fotos: apagar as minhas" on storage.objects;
create policy "fotos: carregar na minha pasta" on storage.objects for insert to authenticated
  with check (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "fotos: alterar as minhas" on storage.objects for update to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "fotos: apagar as minhas" on storage.objects for delete to authenticated
  using (bucket_id = 'fotos' and ((storage.foldername(name))[1] = (select auth.uid())::text or app_private.is_staff()));

-- Tabelas legíveis (vistas) por cima de app_rows, para consultar os dados no Table Editor.
-- security_invoker = true: respeitam as regras de acesso de app_rows. Não são expostas na API.
create or replace function app_private.img(t text) returns text
language sql immutable set search_path = '' as $$
  select case when t is null or t = '' then null when t like 'data:%' then '(imagem guardada nos dados)' else t end $$;
create or replace function app_private.ts(t text) returns timestamptz
language sql immutable set search_path = '' as $$
  select case when t ~ '^\d{4}-\d{2}-\d{2}' then t::timestamptz else null end $$;
grant execute on function app_private.img(text), app_private.ts(text) to authenticated;

create or replace view public.contas with (security_invoker = true) as
select u.id, u.data->>'name' as nome, p.data->>'email' as email,
       case u.data->>'role' when 'pro' then 'profissional' when 'client' then 'cliente' when 'staff' then 'administração' else u.data->>'role' end as tipo,
       nullif(u.data->>'staff', '') as administracao, u.data->>'status' as estado, u.data->>'city' as cidade, u.data->>'gender' as genero,
       (u.data->'onboarding'->>'completed')::boolean as perfil_completo, app_private.img(u.data->>'avatar') as fotografia,
       coalesce((u.data->>'presentation')::boolean, false) as exemplo,
       app_private.ts(u.data->>'createdAt') as criada_em, app_private.ts(u.data->>'lastLogin') as ultima_entrada
from public.app_rows u left join public.app_rows p on p.tbl = 'users_private' and p.id = u.id
where u.tbl = 'users';

create or replace view public.profissionais with (security_invoker = true) as
select p.id, u.data->>'name' as nome,
       coalesce((select string_agg(x, ', ') from jsonb_array_elements_text(case when jsonb_typeof(p.data->'professions') = 'array' then p.data->'professions' else '[]'::jsonb end) x), p.data->>'profession') as profissoes,
       (select string_agg(x, ', ') from jsonb_array_elements_text(case when jsonb_typeof(p.data->'specialties') = 'array' then p.data->'specialties' else '[]'::jsonb end) x) as especialidades,
       p.data->>'city' as cidade, p.data->>'zone' as zona, (p.data->>'yearsExp')::numeric as anos_experiencia,
       coalesce((p.data->>'published')::boolean, false) as publicado, coalesce((p.data->>'verified')::boolean, false) as verificado,
       p.data->>'verificationStatus' as validacao, p.data->>'homeSpec' as area_na_pagina_inicial, app_private.img(p.data->>'cover') as capa,
       jsonb_array_length(case when jsonb_typeof(p.data->'gallery') = 'array' then p.data->'gallery' else '[]'::jsonb end) as fotos_na_galeria,
       coalesce((p.data->>'presentation')::boolean, false) as exemplo, app_private.ts(p.data->>'createdAt') as criado_em
from public.app_rows p left join public.app_rows u on u.tbl = 'users' and u.id = p.id
where p.tbl = 'pros';

create or replace view public.fotografias with (security_invoker = true) as
select u.id as conta_id, u.data->>'name' as nome, 'perfil' as tipo, app_private.img(u.data->>'avatar') as endereco,
       coalesce(pr.data->>'homePhoto', 'avatar') = 'avatar' and pr.id is not null as na_pagina_inicial, app_private.ts(u.data->>'updatedAt') as data
from public.app_rows u left join public.app_rows pr on pr.tbl = 'pros' and pr.id = u.id
where u.tbl = 'users' and coalesce(u.data->>'avatar', '') <> ''
union all
select p.id, u.data->>'name', 'capa', app_private.img(p.data->>'cover'), p.data->>'homePhoto' = 'cover', app_private.ts(p.data->>'updatedAt')
from public.app_rows p left join public.app_rows u on u.tbl = 'users' and u.id = p.id
where p.tbl = 'pros' and coalesce(p.data->>'cover', '') <> ''
union all
select p.id, u.data->>'name', case when g->>'kind' = 'video' then 'galeria (vídeo)' else 'galeria' end, app_private.img(g->>'src'),
       p.data->>'homePhoto' = 'g:' || (g->>'id'), app_private.ts(g->>'createdAt')
from public.app_rows p left join public.app_rows u on u.tbl = 'users' and u.id = p.id,
     jsonb_array_elements(case when jsonb_typeof(p.data->'gallery') = 'array' then p.data->'gallery' else '[]'::jsonb end) g
where p.tbl = 'pros';

create or replace view public.servicos with (security_invoker = true) as
select s.id, s.data->>'proId' as profissional_id, u.data->>'name' as profissional, s.data->>'title' as titulo, s.data->>'type' as tipo,
       s.data->>'modality' as modalidade, (s.data->>'durationMin')::int as duracao_min, round((s.data->>'priceCents')::numeric / 100, 2) as preco_eur,
       coalesce((s.data->>'active')::boolean, true) as ativo, app_private.ts(s.data->>'createdAt') as criado_em
from public.app_rows s left join public.app_rows u on u.tbl = 'users' and u.id = s.data->>'proId'
where s.tbl = 'services';

create or replace view public.marcacoes with (security_invoker = true) as
select b.id, c.data->>'name' as cliente, pu.data->>'name' as profissional, b.data->>'serviceTitle' as servico,
       b.data->>'date' as dia, b.data->>'time' as hora, b.data->>'modality' as modalidade, b.data->>'status' as estado,
       b.data->>'clientId' as cliente_id, b.data->>'proId' as profissional_id, app_private.ts(b.data->>'createdAt') as criada_em
from public.app_rows b
left join public.app_rows c on c.tbl = 'users' and c.id = b.data->>'clientId'
left join public.app_rows pu on pu.tbl = 'users' and pu.id = b.data->>'proId'
where b.tbl = 'bookings';

create or replace view public.avaliacoes with (security_invoker = true) as
select r.id, pu.data->>'name' as profissional, c.data->>'name' as cliente, (r.data->>'rating')::int as estrelas, r.data->>'text' as texto,
       r.data->>'reply' as resposta, app_private.ts(r.data->>'createdAt') as criada_em
from public.app_rows r
left join public.app_rows c on c.tbl = 'users' and c.id = r.data->>'clientId'
left join public.app_rows pu on pu.tbl = 'users' and pu.id = r.data->>'proId'
where r.tbl = 'reviews';

create or replace view public.mensagens with (security_invoker = true) as
select m.id, m.data->>'convId' as conversa_id, u.data->>'name' as remetente, m.data->>'text' as texto, app_private.ts(m.data->>'createdAt') as enviada_em
from public.app_rows m left join public.app_rows u on u.tbl = 'users' and u.id = m.data->>'senderId'
where m.tbl = 'messages';

create or replace view public.notificacoes with (security_invoker = true) as
select n.id, u.data->>'name' as para, n.data->>'text' as texto, coalesce((n.data->>'read')::boolean, false) as lida, app_private.ts(n.data->>'createdAt') as criada_em
from public.app_rows n left join public.app_rows u on u.tbl = 'users' and u.id = n.data->>'userId'
where n.tbl = 'notifications';

create or replace view public.publicacoes with (security_invoker = true) as
select p.id, u.data->>'name' as autor, p.data->>'type' as tipo, p.data->>'text' as texto, app_private.img(p.data->'media'->>'src') as imagem, app_private.ts(p.data->>'createdAt') as criada_em
from public.app_rows p left join public.app_rows u on u.tbl = 'users' and u.id = p.data->>'authorId'
where p.tbl = 'posts';

create or replace view public.patrocinios with (security_invoker = true) as
select s.id, s.data->>'name' as nome, s.data->>'goal' as objetivo, coalesce((s.data->>'active')::boolean, false) as ativo,
       app_private.img(s.data->>'image') as imagem, (s.data->'stats'->>'views')::int as visualizacoes, (s.data->'stats'->>'clicks')::int as cliques
from public.app_rows s where s.tbl = 'sponsors';

revoke all on public.contas, public.profissionais, public.fotografias, public.servicos, public.marcacoes, public.avaliacoes,
  public.mensagens, public.notificacoes, public.publicacoes, public.patrocinios from anon, authenticated;
