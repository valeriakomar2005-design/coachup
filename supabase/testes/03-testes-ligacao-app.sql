\set ON_ERROR_STOP 0
\set QUIET 1
-- simular o Supabase
create role anon; create role authenticated;
grant usage on schema public to anon, authenticated;
create schema auth; grant usage on schema auth to anon, authenticated;
create table auth.users (id uuid primary key, email text);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.uid', true),'')::uuid $$;
grant execute on function auth.uid() to anon, authenticated;
\i ligacao-app.sql
\i ligacao-app.sql
insert into auth.users values ('00000000-0000-0000-0000-00000000000a','varimahe@umaia.pt'),('00000000-0000-0000-0000-00000000000b','rita@x.pt'),('00000000-0000-0000-0000-00000000000c','ana@x.pt'),('00000000-0000-0000-0000-00000000000d','mau@x.pt');
create table res(n int, teste text, ok boolean);
create function chk(n int, t text, ok boolean) returns void language sql as $$ insert into res values (n,t,ok) $$;
grant insert on res to anon, authenticated; grant execute on function chk to anon, authenticated;
\set A '00000000-0000-0000-0000-00000000000a'
\set B '00000000-0000-0000-0000-00000000000b'
\set C '00000000-0000-0000-0000-00000000000c'
\set D '00000000-0000-0000-0000-00000000000d'
-- 1 dono cria a conta de administração
set role authenticated; set request.uid = :'A';
insert into app_rows (tbl,id,data,public,members) values ('users',:'A','{"role":"staff","staff":"admin","status":"ativo","name":"Admin"}',true,array[:'A']);
reset role; select chk(1,'dono fica administrador', (select data->>'staff' from app_rows where id=:'A')='admin');
-- 2 Rita (PT) cria conta, perfil, dados privados e documentos
set role authenticated; set request.uid = :'B';
insert into app_rows values ('users',:'B','{"role":"pro","name":"Rita","staff":"admin"}',true,array[:'B']);
insert into app_rows values ('users_private',:'B','{"email":"rita@x.pt"}',false,array[:'B']);
insert into app_rows values ('pros',:'B','{"userId":"x","verified":true,"verificationStatus":"verificado"}',true,array[:'B']);
insert into app_rows values ('pro_docs',:'B','{"documents":[1]}',false,array[:'B']);
insert into app_rows values ('services','s1','{"proId":"b"}',true,array[:'B']);
reset role;
select chk(2,'quem não é dono não se faz administrador', (select data->'staff' from app_rows where tbl='users' and id=:'B')='null'::jsonb);
select chk(3,'PT não se dá o selo de verificado', (select data->>'verified' from app_rows where tbl='pros' and id=:'B')='false' and (select data->>'verificationStatus' from app_rows where tbl='pros' and id=:'B')='pendente');
-- 4 visitante sem sessão vê o público mas não o privado
set role anon; set request.uid = '';
select chk(4,'visitante vê perfis e serviços, não vê email nem documentos', (select count(*) from app_rows where tbl in ('users','pros','services'))=4 and (select count(*) from app_rows where tbl in ('users_private','pro_docs'))=0);
-- 5 visitante não escreve
do $$ begin begin insert into app_rows values ('posts','p0','{}',true,'{}'); perform chk(5,'visitante não escreve',false); exception when others then perform chk(5,'visitante não escreve',true); end; end $$;
reset role;
-- 6 cliente Ana marca com a Rita; Rita vê a marcação, Mau não
set role authenticated; set request.uid = :'C';
insert into app_rows values ('users',:'C','{"role":"client","name":"Ana"}',true,array[:'C']);
insert into app_rows values ('users_private',:'C','{"email":"ana@x.pt","health":{"lesao":"joelho"}}',false,array[:'C',:'B']);
insert into app_rows values ('bookings','b1','{"clientId":"c","proId":"b","status":"pendente"}',false,array[:'C',:'B']);
insert into app_rows values ('notifications','n1','{"userId":"b"}',false,array[:'B',:'C']);
reset role;
set role authenticated; set request.uid = :'B';
select chk(6,'PT vê a marcação e a saúde da cliente que marcou', (select count(*) from app_rows where id='b1')=1 and (select count(*) from app_rows where tbl='users_private' and id=:'C')=1);
update app_rows set data = data || '{"status":"aceite"}' where id='b1';
reset role; select chk(7,'PT aceita a marcação', (select data->>'status' from app_rows where id='b1')='aceite');
set role authenticated; set request.uid = :'D';
select chk(8,'outra conta não vê marcação, saúde nem notificações alheias', (select count(*) from app_rows where tbl in ('bookings','users_private','notifications','pro_docs'))=0);
-- 9 outra conta não altera nem apaga o que não é seu
update app_rows set data='{"name":"hack"}' where tbl='users' and id=:'B';
delete from app_rows where tbl='services' and id='s1';
reset role; select chk(9,'outra conta não altera nem apaga dados alheios', (select data->>'name' from app_rows where tbl='users' and id=:'B')='Rita' and exists(select 1 from app_rows where id='s1'));
-- 10 não pode criar linha com o id de outra pessoa
set role authenticated; set request.uid = :'D';
do $$ begin begin insert into app_rows values ('users','00000000-0000-0000-0000-00000000000b','{}',true,array['00000000-0000-0000-0000-00000000000d']); perform chk(10,'não se faz passar por outra conta',false); exception when others then perform chk(10,'não se faz passar por outra conta',true); end; end $$;
do $$ begin begin insert into app_rows values ('settings','main','{}',true,array['00000000-0000-0000-0000-00000000000d']); perform chk(11,'só a administração muda a configuração',false); exception when others then perform chk(11,'só a administração muda a configuração',true); end; end $$;
-- 12 conta suspensa não se reativa
reset role; update app_rows set data = data || '{"status":"suspensa"}' where tbl='users' and id=:'D';
insert into app_rows values ('users',:'D','{"role":"client","status":"suspensa"}',true,array[:'D']) on conflict (tbl,id) do update set data = excluded.data;
set role authenticated; set request.uid = :'D';
update app_rows set data = data || '{"status":"ativo"}' where tbl='users' and id=:'D';
reset role; select chk(12,'conta suspensa não se reativa sozinha', (select data->>'status' from app_rows where tbl='users' and id=:'D')='suspensa');
-- 13 administração vê tudo, valida a PT, cria configuração
set role authenticated; set request.uid = :'A';
select chk(13,'administração vê dados privados', (select count(*) from app_rows where tbl in ('users_private','bookings','pro_docs'))=4);
update app_rows set data = data || '{"verified":true,"verificationStatus":"verificado"}' where tbl='pros' and id=:'B';
insert into app_rows values ('settings','main','{"a":1}',true,'{}');
reset role; select chk(14,'administração valida a PT e muda a configuração', (select data->>'verified' from app_rows where tbl='pros' and id=:'B')='true' and exists(select 1 from app_rows where tbl='settings'));
-- 15 upsert do próprio (como a app faz)
set role authenticated; set request.uid = :'B';
insert into app_rows values ('pros',:'B','{"userId":"x","verified":false,"verificationStatus":"verificado","bio":"nova"}',true,array[:'B']) on conflict (tbl,id) do update set data=excluded.data, public=excluded.public, members=excluded.members;
reset role; select chk(15,'PT edita o perfil sem perder o selo', (select data->>'bio' from app_rows where tbl='pros' and id=:'B')='nova' and (select data->>'verified' from app_rows where tbl='pros' and id=:'B')='true');
-- 16 contador de visitas: qualquer conta
set role authenticated; set request.uid = :'D';
insert into app_rows values ('profileViews','v1','{"proId":"b","count":1}',true,array[:'B']);
reset role; select chk(16,'contador de visitas funciona', exists(select 1 from app_rows where id='v1'));
-- 17 a PT apaga a sua publicação
set role authenticated; set request.uid = :'B';
insert into app_rows values ('posts','p1','{}',true,array[:'B']); delete from app_rows where tbl='posts' and id='p1';
reset role; select chk(17,'PT apaga a própria publicação', not exists(select 1 from app_rows where id='p1'));
select n, ok, teste from res order by n;
select count(*) filter (where ok) || ' de ' || count(*) || ' testes passaram' from res;
