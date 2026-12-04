-- Staff profiles for the Home page (run once).
-- Paste into Supabase -> SQL Editor -> New query -> Run.

create table if not exists public.staff_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  employee_no text,
  job_title text,
  department text,
  phone text,
  email text,
  emergency_contact text,
  join_date date,
  notes text,
  updated_at timestamptz not null default now()
);

alter table public.staff_profiles enable row level security;

drop policy if exists "profiles read own or supervisor" on public.staff_profiles;
create policy "profiles read own or supervisor" on public.staff_profiles
  for select to authenticated
  using (user_id = auth.uid() or (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');

drop policy if exists "profiles insert own or supervisor" on public.staff_profiles;
create policy "profiles insert own or supervisor" on public.staff_profiles
  for insert to authenticated
  with check (user_id = auth.uid() or (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');

drop policy if exists "profiles update own or supervisor" on public.staff_profiles;
create policy "profiles update own or supervisor" on public.staff_profiles
  for update to authenticated
  using (user_id = auth.uid() or (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor')
  with check (user_id = auth.uid() or (auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');
