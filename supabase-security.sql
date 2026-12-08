-- Fleet Master - database security rules.
-- Run once in Supabase -> SQL Editor -> New query -> Run.
-- This file only tightens access. It does not delete rows or existing policies.
-- To undo, drop the four "fm state ..." policies (commands at the bottom).

-- 1. Make sure row level security is on for the shared schedule table.
alter table public.scheduler_state enable row level security;

-- 2. Only real staff accounts (supervisor or mechanic) may read the shared data.
--    A self-registered account with no role sees nothing.
drop policy if exists "fm state read staff only" on public.scheduler_state;
create policy "fm state read staff only" on public.scheduler_state
  as restrictive for select to anon, authenticated
  using ((auth.jwt() -> 'app_metadata' ->> 'role') in ('supervisor', 'mechanic'));

-- 3. Only supervisors may insert, update or delete the shared data.
drop policy if exists "fm state insert supervisor only" on public.scheduler_state;
create policy "fm state insert supervisor only" on public.scheduler_state
  as restrictive for insert to anon, authenticated
  with check ((auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');

drop policy if exists "fm state update supervisor only" on public.scheduler_state;
create policy "fm state update supervisor only" on public.scheduler_state
  as restrictive for update to anon, authenticated
  using ((auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor')
  with check ((auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');

drop policy if exists "fm state delete supervisor only" on public.scheduler_state;
create policy "fm state delete supervisor only" on public.scheduler_state
  as restrictive for delete to anon, authenticated
  using ((auth.jwt() -> 'app_metadata' ->> 'role') = 'supervisor');

-- 4. Check the result.
select policyname, permissive, cmd, roles, qual, with_check
from pg_policies
where schemaname = 'public' and tablename = 'scheduler_state'
order by policyname;

-- To undo:
-- drop policy if exists "fm state read staff only" on public.scheduler_state;
-- drop policy if exists "fm state insert supervisor only" on public.scheduler_state;
-- drop policy if exists "fm state update supervisor only" on public.scheduler_state;
-- drop policy if exists "fm state delete supervisor only" on public.scheduler_state;
