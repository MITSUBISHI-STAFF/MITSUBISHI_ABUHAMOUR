-- Run on the Fleet Master Supabase project. No key material in this file.
begin;
create extension if not exists pg_net;
create table if not exists public.fm_push_devices (
  endpoint text primary key,
  owner_id uuid not null references auth.users(id) on delete cascade,
  keys jsonb not null
);
create table if not exists public.fm_push_keys (
  id int primary key check(id=1), pair jsonb not null
);
create table if not exists public.fm_push_jobs (
  id uuid primary key default gen_random_uuid(),
  created_at timestamptz not null default now(), recipients jsonb not null
);
alter table public.fm_push_devices enable row level security;
alter table public.fm_push_keys enable row level security;
alter table public.fm_push_jobs enable row level security;
revoke all on public.fm_push_keys, public.fm_push_devices, public.fm_push_jobs from public, anon, authenticated;
grant select,insert,update,delete on public.fm_push_keys,public.fm_push_devices,public.fm_push_jobs to service_role;

-- Match the app's usernameToEmail convention using the authenticated account,
-- never a user-editable display name. Ambiguous names receive no personal alerts.
create or replace function public.fm_queue_push() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  a jsonb := old.state::jsonb;
  b jsonb := new.state::jsonb;
  audience jsonb;
  ticket uuid;
  today_key text := to_char(now() at time zone 'Asia/Qatar','YYYY-MM-DD');
begin
  if new.id <> 'main' or not exists(select 1 from public.fm_push_devices) then return new; end if;
  with roster as (
    select person->>'id' staff_id,
      trim(both '.' from regexp_replace(lower(person->>'name'),'[^a-z0-9]+','.','g')) || '@abuh.local' login
    from jsonb_array_elements(coalesce(b->'mechanics','[]') || coalesce(b->'officeStaff','[]')) person
  ), staff as (
    select u.id, coalesce(u.raw_app_meta_data->>'fleet_staff_id', r.staff_id) staff_id
    from auth.users u left join (
      select login,min(staff_id) staff_id from roster group by login having count(*)=1
    ) r on r.login=lower(u.email)
    where u.raw_app_meta_data->>'role' in ('supervisor','mechanic')
      and (u.banned_until is null or u.banned_until < now()) and u.deleted_at is null
      and exists(select 1 from public.fm_push_devices d where d.owner_id=u.id)
  ), changes as (
    select 'announcement' kind, null::text staff_id where exists(
      select 1 from jsonb_array_elements(b->'announcements') n
      where not exists(select 1 from jsonb_array_elements(a->'announcements') o where o->>'id'=n->>'id')
    )
    union
    select 'leave',n->>'mechId' from jsonb_array_elements(b->'leaveRequests') n
      where n->>'status'='approved' and not exists(
        select 1 from jsonb_array_elements(a->'leaveRequests') o
        where o->>'id'=n->>'id' and o->>'status'='approved')
    union
    select 'leave',n->>'mechId' from jsonb_array_elements(b->'leaves') n
      where n->>'end'>=today_key and not exists(
        select 1 from jsonb_array_elements(a->'leaves') o where o->>'id'=n->>'id')
    union
    select 'shift',n->>'id' from jsonb_array_elements(b->'mechanics') n
      join jsonb_array_elements(a->'mechanics') o on n->>'id'=o->>'id'
      where n->>'shift' is distinct from o->>'shift'
    union
    select 'shift',k from jsonb_each(a->'days') o
      full join jsonb_each(b->'days') n using(key)
      cross join lateral jsonb_object_keys(coalesce(o.value->'shifts','{}') || coalesce(n.value->'shifts','{}')) k
      where coalesce(n.key,o.key)>=today_key and o.value->'shifts'->>k is distinct from n.value->'shifts'->>k
  )
  select jsonb_agg(distinct jsonb_build_object('owner',s.id,'kind',c.kind)) into audience
  from staff s join changes c on c.kind='announcement' or c.staff_id=s.staff_id;
  if audience is null then return new; end if;
  delete from public.fm_push_jobs where created_at < now()-interval '1 hour';
  insert into public.fm_push_jobs(recipients) values(audience) returning id into ticket;
  -- One-time random job ID only. No schedule, private keys or staff data in the request.
  perform net.http_post(url:='https://biqghqmmwdaqfhwzeboq.supabase.co/functions/v1/fleet-push',
    body:=jsonb_build_object('ticket',ticket), timeout_milliseconds:=30000);
  return new;
exception when others then
  raise warning 'Fleet push queue failed (%)',sqlstate;
  return new;
end $$;
revoke all on function public.fm_queue_push() from public,anon,authenticated;
drop trigger if exists fm_push_on_save on public.scheduler_state;
create trigger fm_push_on_save after update of state on public.scheduler_state
  for each row execute function public.fm_queue_push();
commit;
