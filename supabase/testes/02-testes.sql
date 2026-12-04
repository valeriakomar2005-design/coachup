\set QUIET on
grant usage on schema public, auth, storage to authenticated;
grant all on all tables in schema public, storage to authenticated;
grant usage on all sequences in schema public to authenticated;
grant execute on all functions in schema auth to authenticated;
-- utilitários de teste (executam com os direitos de quem chama)
create table t_res (n int, name text, ok boolean, detail text);
grant all on t_res to authenticated;
create function t_as(u text) returns void language sql as $$ select set_config('request.uid', u, false) $$;
create function t_rows(q text) returns int language plpgsql as $$ declare n int; begin execute q; get diagnostics n = row_count; return n; exception when others then return -1; end $$;
create function t_count(q text) returns int language plpgsql as $$ declare n int; begin execute 'select count(*) from (' || q || ') s' into n; return n; exception when others then return -1; end $$;
create function t_ok(n int, name text, ok boolean, detail text default '') returns void language sql as $$ insert into t_res values (n, name, ok, detail) $$;

-- pessoas de teste
\set C1 '''11111111-1111-1111-1111-111111111111'''
\set C2 '''44444444-4444-4444-4444-444444444444'''
\set P1 '''22222222-2222-2222-2222-222222222222'''
\set P2 '''33333333-3333-3333-3333-333333333333'''
\set P3 '''55555555-5555-5555-5555-555555555555'''
\set AD '''66666666-6666-6666-6666-666666666666'''
insert into auth.users(id,email,raw_user_meta_data) values
 (:C1,'sara@teste.pt','{"name":"Sara"}'),
 (:C2,'joana@teste.pt','{"name":"Joana","role":"staff"}'),
 (:P1,'ana@teste.pt','{"name":"Ana","role":"pro"}'),
 (:P2,'rui@teste.pt','{"name":"Rui","role":"pro"}'),
 (:P3,'eva@teste.pt','{"name":"Eva","role":"pro"}'),
 (:AD,'admin@teste.pt','{"name":"Admin"}');
\set ON_ERROR_STOP 1
update profiles set role='staff' where id=:AD;
\set ON_ERROR_STOP 0
select t_ok(0,'(preparação) admin criado no SQL Editor', (select role='staff' from profiles where id=:AD));
insert into pros(user_id,profession,published,compat_done) values (:P1,'PT',true,true),(:P2,'PT',true,false),(:P3,'Nutricionista',false,true);
insert into client_health(user_id,consent,conditions) values (:C1,true,'{joelhos}'),(:C2,false,'{coluna}');
insert into services(pro_id,type,title,price_cents) values (:P1,'sessao','Sessão 1:1',3000);
insert into conversations(id,participants) values ('aaaaaaaa-0000-0000-0000-000000000001', array[:C1,:P1]::uuid[]);
insert into messages(conv_id,sender_id,text) values ('aaaaaaaa-0000-0000-0000-000000000001',:C1,'Olá Ana');
insert into sponsors(name,link,active) values ('Ativo','https://a.pt',true),('Inativo','https://b.pt',false);

set role authenticated;

-- 1 Registo cria perfil automaticamente, como cliente
select t_as(:C1);
select t_ok(1,'Registo cria o perfil automaticamente (cliente)', (select role='client' and name='Sara' from profiles where id=:C1));
-- 2 Não é possível registar-se como administrador
select t_ok(2,'Registo com role=staff fica cliente', (select role='client' from profiles where id=:C2));
-- 3 Cliente não se promove a administrador
select t_ok(3,'Cliente não se consegue tornar administrador', t_rows($$update profiles set role='staff' where id=auth.uid()$$) = -1);
-- 4 Cliente não edita o perfil de outra pessoa
select t_ok(4,'Ninguém edita o perfil de outra pessoa', t_rows($$update profiles set name='Hacker' where id='22222222-2222-2222-2222-222222222222'$$) = 0);
-- 5 Pesquisa só mostra PTs publicados e com compatibilidade
select t_ok(5,'Pesquisa esconde PTs sem compatibilidade ou não publicados', t_count('select * from pros') = 1);
-- 6 PT não valida o próprio perfil
select t_as(:P1);
select t_ok(6,'PT não valida o próprio perfil', t_rows($$update pros set verification_status='verificado' where user_id=auth.uid()$$) = -1);
-- 7 PT sem marcação não vê dados de saúde
select t_ok(7,'PT sem marcação não vê dados de saúde', t_count('select * from client_health') = 0);
-- 8 Cliente não marca em nome de outro, nem marca já "aceite"
select t_as(:C1);
select t_ok(8,'Cliente não cria marcações em nome de outros nem já aceites',
  t_rows($$insert into bookings(client_id,pro_id,service_title,starts_at,modality) values ('44444444-4444-4444-4444-444444444444','22222222-2222-2222-2222-222222222222','x',now(),'online')$$) = -1
  and t_rows($$insert into bookings(client_id,pro_id,service_title,starts_at,modality,status) values (auth.uid(),'22222222-2222-2222-2222-222222222222','x',now(),'online','aceite')$$) = -1);
insert into bookings(id,client_id,pro_id,service_title,starts_at,modality) values ('bbbbbbbb-0000-0000-0000-000000000001',:C1,:P1,'Sessão 1:1',now(),'online');
-- 9 PT vê saúde só depois de aceitar; outro PT nunca
select t_as(:P1); select t_rows($$update bookings set status='aceite' where id='bbbbbbbb-0000-0000-0000-000000000001'$$);
select t_ok(9,'PT vê a saúde só após aceitar; outros PTs nunca',
  t_count('select * from client_health') = 1 and (select t_as('33333333-3333-3333-3333-333333333333') is null) and t_count('select * from client_health') = 0);
-- 10 Sem consentimento, nenhum PT vê a saúde
select t_as(:C2); insert into bookings(id,client_id,pro_id,service_title,starts_at,modality) values ('bbbbbbbb-0000-0000-0000-000000000002',:C2,:P1,'Sessão',now(),'online');
select t_as(:P1); select t_rows($$update bookings set status='aceite' where id='bbbbbbbb-0000-0000-0000-000000000002'$$);
select t_ok(10,'Sem consentimento, nenhum PT vê a saúde', t_count($$select * from client_health where user_id='44444444-4444-4444-4444-444444444444'$$) = 0);
-- 11 Administração também não vê dados de saúde
select t_as(:AD);
select t_ok(11,'Administração não vê dados de saúde', is_staff() and t_count('select * from client_health') = 0);
-- 12 Mensagens: só os participantes leem e escrevem
select t_as(:P2);
select t_ok(12,'Mensagens só para quem está na conversa',
  t_count('select * from messages') = 0
  and t_rows($$insert into messages(conv_id,sender_id,text) values ('aaaaaaaa-0000-0000-0000-000000000001',auth.uid(),'intruso')$$) = -1);
-- 13 Avaliações só após sessão concluída
select t_as(:C1);
select t_ok(13,'Avaliar só depois de uma sessão concluída',
  t_rows($$insert into reviews(booking_id,pro_id,client_id,rating) values ('bbbbbbbb-0000-0000-0000-000000000001','22222222-2222-2222-2222-222222222222',auth.uid(),5)$$) = -1
  and (select t_as('22222222-2222-2222-2222-222222222222') is null)
  and t_rows($$update bookings set status='concluida' where id='bbbbbbbb-0000-0000-0000-000000000001'$$) = 1
  and (select t_as('11111111-1111-1111-1111-111111111111') is null)
  and t_rows($$insert into reviews(booking_id,pro_id,client_id,rating) values ('bbbbbbbb-0000-0000-0000-000000000001','22222222-2222-2222-2222-222222222222',auth.uid(),5)$$) = 1);
-- 14 Denúncias: qualquer conta denuncia, só a administração vê
select t_ok(14,'Denúncias: cliente denuncia mas não as vê; administração vê',
  t_rows($$insert into reports(target_type,target_id,reporter_id,reason) values ('pro','x',auth.uid(),'spam')$$) = 1
  and t_count('select * from reports') = 0
  and (select t_as('66666666-6666-6666-6666-666666666666') is null)
  and t_count('select * from reports') = 1);
-- 15 Patrocínios: só a administração gere; inativos e links inseguros bloqueados
select t_as(:C1);
select t_ok(15,'Patrocínios: só a administração gere; inativos escondidos; links só https',
  t_count('select * from sponsors') = 1
  and t_rows($$insert into sponsors(name,link) values ('Falso','https://x.pt')$$) = -1
  and (select t_as('66666666-6666-6666-6666-666666666666') is null)
  and t_rows($$insert into sponsors(name,link) values ('Inseguro','http://x.pt')$$) = -1
  and t_rows($$insert into sponsors(name,link) values ('Novo','https://novo.pt')$$) = 1);

reset role;
\pset format aligned
\pset tuples_only off
select n as "#", case when ok then 'PASSOU' else 'FALHOU' end as resultado, name as teste from t_res order by n;
select count(*) filter (where ok) as passaram, count(*) as total from t_res;
