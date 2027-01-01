-- CoachUp: aprovação obrigatória dos profissionais (jan 2027)
CREATE OR REPLACE FUNCTION app_private.guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  owner_ok boolean;
begin
  new.updated_at := now();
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
      -- um perfil novo nunca nasce verificado nem aprovado: só a administração o pode fazer
      new.data := new.data || '{"verified":false,"approved":false,"approvedAt":null,"approvedBy":null}'::jsonb;
      if new.data->>'verificationStatus' in ('verificado', 'rejeitado') then
        new.data := new.data || '{"verificationStatus":"pendente"}'::jsonb;
      end if;
    else
      new.data := new.data || jsonb_build_object(
        'verified', old.data->'verified',
        'verificationNote', old.data->'verificationNote',
        'featuredUntil', old.data->'featuredUntil',
        'approved', coalesce(old.data->'approved', 'false'::jsonb),
        'approvedAt', old.data->'approvedAt',
        'approvedBy', old.data->'approvedBy');
      if new.data->>'verificationStatus' in ('verificado', 'rejeitado')
         and new.data->>'verificationStatus' is distinct from old.data->>'verificationStatus' then
        new.data := new.data || jsonb_build_object('verificationStatus', old.data->'verificationStatus');
      end if;
    end if;
  end if;
  return new;
end $function$;

alter table public.profissionais add column if not exists aprovado boolean not null default false;
comment on column public.profissionais.aprovado is 'A administração aprovou o perfil: só os aprovados aparecem aos clientes.';

CREATE OR REPLACE FUNCTION app_private.sync_tables()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  truncate public.comentarios, public.publicacoes, public.mensagens, public.conversas, public.notificacoes, public.favoritos,
           public.avaliacoes, public.marcacoes, public.servicos, public.documentos, public.fotografias, public.profissionais,
           public.denuncias, public.patrocinios, public.contas;

  insert into public.contas
  select u.id, coalesce(u.data->>'name', '(sem nome)'), p.data->>'email',
         case u.data->>'role' when 'pro' then 'profissional' when 'staff' then 'administração' else 'cliente' end,
         nullif(nullif(u.data->>'staff', ''), 'null'), coalesce(u.data->>'status', 'ativo'), nullif(u.data->>'city', ''), u.data->>'gender',
         p.data->>'phone', app_private.arr(coalesce(u.data->'goals', p.data->'goals')), app_private.img(u.data->>'avatar'),
         coalesce(app_private.bool(u.data->'onboarding'->>'completed'), false), coalesce(app_private.bool(u.data->>'presentation'), false),
         app_private.ts(u.data->>'createdAt'), app_private.ts(u.data->>'lastLogin')
  from public.app_rows u left join public.app_rows p on p.tbl = 'users_private' and p.id = u.id
  where u.tbl = 'users';

  insert into public.profissionais
  select p.id, p.data->>'headline',
         case when jsonb_typeof(p.data->'professions') = 'array' then app_private.arr(p.data->'professions') else array_remove(string_to_array(p.data->>'profession', ' · '), '') end,
         app_private.arr(p.data->'specialties') || app_private.arr(p.data->'customSpecialties'), app_private.arr(p.data->'modalities'), app_private.arr(p.data->'languages'),
         p.data->>'bio', nullif(p.data->>'city', ''), nullif(p.data->>'zone', ''), nullif(p.data->>'gym', ''), app_private.num(p.data->>'yearsExp'),
         p.data->>'qualifications', p.data->>'methodology',
         coalesce(app_private.bool(p.data->>'published'), false), coalesce(app_private.bool(p.data->>'verified'), false), p.data->>'verificationStatus',
         p.data->>'homeSpec', p.data->>'homePhoto', app_private.img(p.data->>'cover'), p.data->>'plan', p.data->>'responseTime',
         coalesce(app_private.bool(p.data->>'presentation'), false), app_private.ts(p.data->>'createdAt'),
         coalesce(app_private.bool(p.data->>'approved'), false)
  from public.app_rows p where p.tbl = 'pros' and exists (select 1 from public.contas c where c.id = p.id);

  -- fotografia da página inicial: a escolhida pelo profissional; se não escolheu, a de perfil
  insert into public.fotografias
  select 'perfil:' || u.id, u.id, 'perfil', app_private.img(u.data->>'avatar'),
         exists (select 1 from public.app_rows pr where pr.tbl = 'pros' and pr.id = u.id and coalesce(nullif(pr.data->>'homePhoto', ''), 'avatar') = 'avatar'),
         app_private.ts(u.data->>'updatedAt')
  from public.app_rows u where u.tbl = 'users' and coalesce(u.data->>'avatar', '') <> ''
  union all
  select 'capa:' || p.id, p.id, 'capa', app_private.img(p.data->>'cover'), coalesce(p.data->>'homePhoto' = 'cover', false), app_private.ts(p.data->>'updatedAt')
  from public.app_rows p where p.tbl = 'pros' and coalesce(p.data->>'cover', '') <> '' and exists (select 1 from public.contas c where c.id = p.id)
  union all
  select 'galeria:' || p.id || ':' || coalesce(g->>'id', md5(g::text)), p.id, case when g->>'kind' = 'video' then 'galeria (vídeo)' else 'galeria' end,
         app_private.img(g->>'src'), coalesce(p.data->>'homePhoto' = 'g:' || (g->>'id'), false), app_private.ts(g->>'createdAt')
  from public.app_rows p, jsonb_array_elements(case when jsonb_typeof(p.data->'gallery') = 'array' then p.data->'gallery' else '[]'::jsonb end) g
  where p.tbl = 'pros' and exists (select 1 from public.contas c where c.id = p.id);

  insert into public.documentos
  select d.id || ':' || coalesce(x->>'id', md5(x::text)), d.id, x->>'name', x->>'status', app_private.ts(x->>'uploadedAt')
  from public.app_rows d, jsonb_array_elements(case when jsonb_typeof(d.data->'documents') = 'array' then d.data->'documents' else '[]'::jsonb end) x
  where d.tbl = 'pro_docs' and exists (select 1 from public.profissionais pf where pf.id = d.id);

  insert into public.servicos
  select s.id, s.data->>'proId', coalesce(s.data->>'title', '(sem título)'), s.data->>'description', s.data->>'type', s.data->>'modality',
         app_private.num(s.data->>'durationMin')::int, app_private.num(s.data->>'sessions')::int, round(app_private.num(s.data->>'priceCents') / 100, 2),
         coalesce(app_private.bool(s.data->>'active'), true), app_private.ts(s.data->>'createdAt')
  from public.app_rows s where s.tbl = 'services' and exists (select 1 from public.profissionais pf where pf.id = s.data->>'proId');

  insert into public.marcacoes
  select b.id, b.data->>'clientId', b.data->>'proId', b.data->>'serviceId', b.data->>'serviceTitle', app_private.dia(b.data->>'date'), b.data->>'time',
         app_private.num(b.data->>'durationMin')::int, b.data->>'modality',
         coalesce(case when jsonb_typeof(b.data->'place') = 'object' then b.data->'place'->>'label' else b.data->>'place' end, b.data->>'address'),
         b.data->>'status', app_private.ts(b.data->>'createdAt')
  from public.app_rows b where b.tbl = 'bookings'
    and exists (select 1 from public.contas c where c.id = b.data->>'clientId') and exists (select 1 from public.profissionais pf where pf.id = b.data->>'proId');

  insert into public.avaliacoes
  select r.id, r.data->>'bookingId', r.data->>'proId', (select c.id from public.contas c where c.id = r.data->>'clientId'),
         greatest(1, least(5, coalesce(app_private.num(r.data->>'rating')::int, 5))), r.data->>'text', r.data->>'reply', app_private.ts(r.data->>'createdAt')
  from public.app_rows r where r.tbl = 'reviews' and exists (select 1 from public.profissionais pf where pf.id = r.data->>'proId');

  insert into public.conversas
  select c.id, app_private.arr(c.data->'participants'), app_private.ts(c.data->>'lastAt'), app_private.ts(c.data->>'createdAt')
  from public.app_rows c where c.tbl = 'conversations';

  insert into public.mensagens
  select m.id, m.data->>'convId', (select c.id from public.contas c where c.id = m.data->>'senderId'), m.data->>'text', app_private.ts(m.data->>'createdAt')
  from public.app_rows m where m.tbl = 'messages' and exists (select 1 from public.conversas cv where cv.id = m.data->>'convId');

  insert into public.notificacoes
  select n.id, n.data->>'userId', n.data->>'text', coalesce(app_private.bool(n.data->>'read'), false), app_private.ts(n.data->>'createdAt')
  from public.app_rows n where n.tbl = 'notifications' and exists (select 1 from public.contas c where c.id = n.data->>'userId');

  insert into public.favoritos
  select f.id, f.data->>'userId', f.data->>'proId', app_private.ts(f.data->>'createdAt')
  from public.app_rows f where f.tbl = 'favorites'
    and exists (select 1 from public.contas c where c.id = f.data->>'userId') and exists (select 1 from public.profissionais pf where pf.id = f.data->>'proId');

  insert into public.publicacoes
  select p.id, p.data->>'authorId', p.data->>'type', p.data->>'text', app_private.img(p.data->'media'->>'src'), app_private.ts(p.data->>'createdAt')
  from public.app_rows p where p.tbl = 'posts' and exists (select 1 from public.contas c where c.id = p.data->>'authorId');

  insert into public.comentarios
  select k.id, k.data->>'postId', (select c.id from public.contas c where c.id = k.data->>'userId'), k.data->>'text', app_private.ts(k.data->>'createdAt')
  from public.app_rows k where k.tbl = 'comments' and exists (select 1 from public.publicacoes pb where pb.id = k.data->>'postId');

  insert into public.patrocinios
  select s.id, s.data->>'name', s.data->>'goal', app_private.bool(s.data->>'active'), app_private.img(s.data->>'image'),
         app_private.num(s.data->'stats'->>'views')::int, app_private.num(s.data->'stats'->>'clicks')::int, app_private.ts(s.data->>'createdAt')
  from public.app_rows s where s.tbl = 'sponsors';

  insert into public.denuncias
  select d.id, (select c.id from public.contas c where c.id = d.data->>'reporterId'), d.data->>'targetType', d.data->>'targetId', d.data->>'reason',
         d.data->>'text', d.data->>'status', app_private.ts(d.data->>'createdAt')
  from public.app_rows d where d.tbl = 'reports';
end $function$;
