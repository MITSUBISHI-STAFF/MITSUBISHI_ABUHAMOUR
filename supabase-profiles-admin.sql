-- Staff profiles: only the main admin account can see everyone.
-- Everyone else can only read/update their own profile.
-- Run once in Supabase -> SQL Editor.

drop policy if exists "profiles read own or supervisor" on public.staff_profiles;
create policy "profiles read own or admin" on public.staff_profiles
  for select to authenticated
  using (user_id = auth.uid() or auth.uid() = '846453fc-beb9-4975-a574-95fe861e896a'::uuid);

drop policy if exists "profiles insert own or supervisor" on public.staff_profiles;
create policy "profiles insert own or admin" on public.staff_profiles
  for insert to authenticated
  with check (user_id = auth.uid() or auth.uid() = '846453fc-beb9-4975-a574-95fe861e896a'::uuid);

drop policy if exists "profiles update own or supervisor" on public.staff_profiles;
create policy "profiles update own or admin" on public.staff_profiles
  for update to authenticated
  using (user_id = auth.uid() or auth.uid() = '846453fc-beb9-4975-a574-95fe861e896a'::uuid)
  with check (user_id = auth.uid() or auth.uid() = '846453fc-beb9-4975-a574-95fe861e896a'::uuid);
