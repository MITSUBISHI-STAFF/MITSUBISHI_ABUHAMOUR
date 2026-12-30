-- A monthly plan can change many shifts. Send only one shift alert per affected person.
begin;
create or replace function fm_branch.rotation_alerts() returns trigger
language plpgsql security definer set search_path='' as $$
declare a jsonb:=old.state::jsonb; b jsonb:=new.state::jsonb; recipients jsonb;
begin
 if new.id<>'main' or a->'monthlyShifts' is not distinct from b->'monthlyShifts' then return new; end if;
 with roster as (
  select p->>'id' mid,p->>'shift' base,trim(both '.' from regexp_replace(lower(p->>'name'),'[^a-z0-9]+','.','g'))||'@abuh.local' login
  from jsonb_array_elements(b->'mechanics') p
 ), changes as (
  select distinct r.mid from roster r cross join jsonb_each(b->'monthlyShifts') n
  where n.key>=to_char(now() at time zone 'Asia/Qatar','YYYY-MM') and
   coalesce(n.value->>r.mid,r.base) is distinct from coalesce(a->'monthlyShifts'->n.key->>r.mid,r.base)
 )
 select jsonb_agg(jsonb_build_object('owner',s.id,'kind','shift')) into recipients
 from fm_branch.staff s left join (select login,min(mid) mid from roster group by login having count(*)=1) r on s.login=r.login
 where coalesce(s.roster_id,r.mid) in (select mid from changes)
 and exists(select 1 from public.fm_push_devices d where d.owner_id=s.id);
 perform fm_branch.dispatch(recipients);
 return new;
exception when others then
 raise warning 'Monthly shift alert failed (%)',sqlstate;
 return new;
end $$;
drop trigger if exists fm_monthly_alerts on public.scheduler_state;
create trigger fm_monthly_alerts after update of state on public.scheduler_state
for each row execute function fm_branch.rotation_alerts();
commit;
