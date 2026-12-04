-- Important Docs storage permissions (run once).
-- Paste into Supabase -> SQL Editor -> New query -> Run.

insert into storage.buckets (id, name, public)
values ('important-docs', 'important-docs', false)
on conflict (id) do nothing;

drop policy if exists "important docs read" on storage.objects;
create policy "important docs read" on storage.objects
  for select to authenticated
  using (bucket_id = 'important-docs' and (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');

drop policy if exists "important docs insert" on storage.objects;
create policy "important docs insert" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'important-docs' and (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');

drop policy if exists "important docs update" on storage.objects;
create policy "important docs update" on storage.objects
  for update to authenticated
  using (bucket_id = 'important-docs' and (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor')
  with check (bucket_id = 'important-docs' and (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');

drop policy if exists "important docs delete" on storage.objects;
create policy "important docs delete" on storage.objects
  for delete to authenticated
  using (bucket_id = 'important-docs' and (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');
