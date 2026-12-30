-- Run after workshop.sql. Cron expressions are in UTC. All dates use Qatar time.
begin;
create or replace function fm_branch.duty_reminder(tomorrow boolean) returns void
language plpgsql security definer set search_path='' as $$
declare day_key text:=to_char((now() at time zone 'Asia/Qatar')::date+tomorrow::int,'YYYY-MM-DD');
 sched jsonb; users jsonb;
begin
 select state::jsonb into sched from public.scheduler_state where id='main';
 with roster as (
  select p->>'id' mid,trim(both '.' from regexp_replace(lower(p->>'name'),'[^a-z0-9]+','.','g'))||'@abuh.local' login
  from jsonb_array_elements(sched->'mechanics') p
 ), subscribers as (
  select s.id,coalesce(s.roster_id,r.mid) mid from fm_branch.staff s
  left join (select login,min(mid) mid from roster group by login having count(*)=1) r on r.login=s.login
  where exists(select 1 from public.fm_push_devices d where d.owner_id=s.id)
 )
 select jsonb_agg(jsonb_build_object('id',mid,'owner',id)) into users from subscribers where mid is not null;
 if users is null then return; end if;
 perform fm_branch.dispatch(jsonb_build_array(jsonb_build_object(
  'kind','duty','date',day_key,'tomorrow',tomorrow,'users',users,
  'schedule', (select jsonb_object_agg(key,value) from jsonb_each(sched)
    where key in ('mechanics','holidays','leaves','days','qcTeam','closedDays','lubeSeed','resetWeekly','monthlyShifts')))));
end $$;
select cron.schedule('fleet-lube-evening','0 15 * * *','select fm_branch.duty_reminder(true)');
select cron.schedule('fleet-lube-morning','0 2 * * *','select fm_branch.duty_reminder(false)');
commit;
