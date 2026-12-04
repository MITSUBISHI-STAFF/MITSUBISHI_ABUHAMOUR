-- Staff directory: visible to all supervisors (run once).
-- Mechanics can still only read their own profile.
-- Paste into Supabase -> SQL Editor -> New query -> Run.

drop policy if exists "profiles read own or admin" on public.staff_profiles;
drop policy if exists "profiles read own or supervisor" on public.staff_profiles;
create policy "profiles read own or supervisor" on public.staff_profiles
  for select to authenticated
  using (user_id = auth.uid() or (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');
