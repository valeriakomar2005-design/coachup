-- =====================================================================
-- CoachUp · fotografias (Storage)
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

-- As tabelas relacionais (contas, profissionais, fotografias, …) estão em tabelas-relacionais.sql.
