-- Additive branch features. The shared scheduler row is never modified here.
begin;
create extension if not exists pg_cron;
create schema if not exists fm_branch;
revoke all on schema fm_branch from public, anon, authenticated;
create or replace view fm_branch.staff as
select id, coalesce(nullif(raw_user_meta_data->>'username',''),split_part(email,'@',1)) as name,
 raw_app_meta_data->>'role' as role, lower(email) login, raw_app_meta_data->>'fleet_staff_id' roster_id
from auth.users where deleted_at is null and (banned_until is null or banned_until<now())
and raw_app_meta_data->>'role' in ('mechanic','supervisor');

create table if not exists fm_branch.items(
 id uuid primary key, owner_id uuid not null, staff_name text not null,
 kind text not null check(kind in ('tool','gloves','supply')),
 item text not null check(length(item) between 1 and 100), qty integer not null check(qty between 1 and 100),
 taken timestamptz not null default now(), returned timestamptz, returned_by text
);
create unique index if not exists one_open_tool on fm_branch.items(lower(item)) where kind='tool' and returned is null;
alter table fm_branch.items add column if not exists revision integer not null default 1;
create table if not exists fm_branch.item_history(
 item_id uuid not null, revision integer not null, actor uuid not null, changed_at timestamptz not null default now(),
 action text not null, previous jsonb not null
);
revoke all on fm_branch.item_history from public,anon,authenticated;
create or replace function public.fm_workshop(action text default 'list', payload jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare person fm_branch.staff; result jsonb; prior fm_branch.items; assigned fm_branch.staff;
 issued timestamptz; back timestamptz; new_kind text;
begin
 select * into strict person from fm_branch.staff where id=auth.uid();
 if action='take' then
   insert into fm_branch.items(id,owner_id,staff_name,kind,item,qty)
   values((payload->>'id')::uuid,person.id,person.name,payload->>'kind',
     case when payload->>'kind'='gloves' then 'Gloves' else trim(payload->>'item') end,
     case when payload->>'kind'='tool' then 1 else (payload->>'qty')::int end)
   on conflict(id) do nothing;
 elsif action='return' then
   update fm_branch.items set returned=now(), returned_by=person.name, revision=revision+1
    where id=(payload->>'id')::uuid and kind='tool' and returned is null
      and (owner_id=person.id or person.role='supervisor');
   if not found then raise exception 'Unable to return this tool'; end if;
 elsif action in ('edit','delete','staff') then
   if person.role<>'supervisor' then raise exception 'Supervisor access required'; end if;
   if action='staff' then
     return (select jsonb_agg(jsonb_build_object('id',s.id,'name',s.name) order by s.name) from fm_branch.staff s);
   end if;
   select * into prior from fm_branch.items where id=(payload->>'id')::uuid for update;
   if not found or prior.revision is distinct from (payload->>'revision')::int then
     raise exception 'Activity changed. Refresh and try again.';
   end if;
   insert into fm_branch.item_history(item_id,revision,actor,action,previous)
     values(prior.id,prior.revision,person.id,action,to_jsonb(prior));
   if action='delete' then
     delete from fm_branch.items where id=prior.id;
   else
     if (payload->>'owner_id')::uuid=prior.owner_id then
       assigned.id:=prior.owner_id; assigned.name:=prior.staff_name;
     else
       select * into strict assigned from fm_branch.staff where id=(payload->>'owner_id')::uuid;
     end if;
     new_kind:=payload->>'kind';
     issued:=(payload->>'taken')::timestamptz;
     back:=case when new_kind='tool' then (payload->>'returned')::timestamptz end;
     if issued>now() or back>now() or back<issued then raise exception 'Check the issue and return times.'; end if;
     update fm_branch.items set owner_id=assigned.id,staff_name=assigned.name,kind=new_kind,
       item=case when new_kind='gloves' then 'Gloves' else trim(payload->>'item') end,
       qty=case when new_kind='tool' then 1 else (payload->>'qty')::int end,
       taken=issued,returned=back,returned_by=case when back is not null then coalesce(prior.returned_by,person.name) end,
       revision=prior.revision+1 where id=prior.id;
   end if;
 elsif action<>'list' then raise exception 'Invalid action'; end if;
 select coalesce(jsonb_agg((case when person.role='supervisor' then to_jsonb(i) else to_jsonb(i)-'owner_id' end)||jsonb_build_object('mine',i.owner_id=person.id)
    order by i.taken desc),'[]') into result from fm_branch.items i
 where (i.kind='tool' and i.returned is null) or
   ((i.owner_id=person.id or person.role='supervisor') and i.taken>now()-interval '90 days');
 return result;
end $$;
revoke all on function public.fm_workshop(text,jsonb) from public,anon;
grant execute on function public.fm_workshop(text,jsonb) to authenticated;

create table if not exists fm_branch.notices(
 id uuid primary key default gen_random_uuid(), author text not null, message text not null,
 files jsonb not null default '[]', translations jsonb not null default '{}',
 priority text not null check(priority in ('Normal','Important','Urgent')),
 audience text not null check(audience in ('all','mechanic','supervisor','selected')),
 targets uuid[] not null default '{}', required boolean not null,
 publish timestamptz not null, expires timestamptz, sent boolean default false not null,
 version int not null default 1, modified timestamptz not null default now(),
 check(expires is null or expires>publish), check(length(message)<=800),
 check(message<>'' or jsonb_array_length(files)>0), check(audience<>'selected' or cardinality(targets)>0)
);
create table if not exists fm_branch.receipts(
 notice uuid references fm_branch.notices on delete cascade, version int, reader uuid,
 opened timestamptz not null default now(), acknowledged timestamptz, primary key(notice,version,reader)
);
create index if not exists fm_due_notices on fm_branch.notices(publish) where not sent;
create or replace function fm_branch.dispatch(j jsonb) returns void
language plpgsql security definer set search_path='' as $$
declare ticket uuid;
begin
 if j is null or jsonb_array_length(j)=0 then return; end if;
 insert into public.fm_push_jobs(recipients) values(j) returning id into ticket;
 perform net.http_post(url:='https://biqghqmmwdaqfhwzeboq.supabase.co/functions/v1/fleet-push',
 body:=jsonb_build_object('ticket',ticket),timeout_milliseconds:=30000);
end $$;
create or replace function fm_branch.publish_due() returns void
language plpgsql security definer set search_path='' as $$
declare n fm_branch.notices;
begin
 for n in update fm_branch.notices set sent=true where not sent and publish<=now() returning * loop
  if n.expires is null or n.expires>now() then
   perform fm_branch.dispatch((select jsonb_agg(jsonb_build_object('owner',s.id,'kind','announcement'))
     from fm_branch.staff s where (n.audience in ('all',s.role) or s.id=any(n.targets))
       and exists(select 1 from public.fm_push_devices d where d.owner_id=s.id)));
  end if;
 end loop;
end $$;

-- The server chooses the reader, role and read timestamps. Clients never receive another team's targeted notices.
create or replace function public.fm_board(action text default 'list', payload jsonb default '{}')
returns jsonb language plpgsql security definer set search_path='' as $$
declare person fm_branch.staff; n fm_branch.notices; nid uuid:=(payload->>'id')::uuid;
 audience_key text:=payload->>'audience'; chosen uuid[]:='{}'; start_at timestamptz;
 result jsonb; people jsonb;
begin
 select * into strict person from fm_branch.staff where id=auth.uid();
 if action in ('save','delete','report') then
   if person.role<>'supervisor' then raise exception 'Supervisor access required'; end if;
   if action='delete' then
     delete from fm_branch.notices where id=nid and version=(payload->>'version')::int;
     if not found then raise exception 'Notice changed. Refresh and retry.'; end if;
   elsif action='report' then
     select * into strict n from fm_branch.notices where id=nid;
     return (select coalesce(jsonb_agg(jsonb_build_object('name',s.name,'opened',r.opened,'ack',r.acknowledged) order by s.name),'[]')
      from fm_branch.staff s left join fm_branch.receipts r on s.id=r.reader and r.notice=n.id and r.version=n.version
      where n.audience in ('all',s.role) or s.id=any(n.targets));
   else
     if audience_key='selected' then
       chosen:=array(select id from fm_branch.staff where id::text in (select jsonb_array_elements_text(payload->'targets')));
       if cardinality(chosen)=0 then raise exception 'Choose at least one staff member'; end if;
     end if;
     start_at:=coalesce((payload->>'publish')::timestamptz,now());
     if nid is null then
       insert into fm_branch.notices(author,message,files,priority,audience,targets,required,publish,expires,translations)
        values(person.name,trim(payload->>'text'),payload->'files',payload->>'priority',audience_key,chosen,
        (payload->>'required')::boolean,start_at,(payload->>'expires')::timestamptz,payload->'translations');
     else
       update fm_branch.notices set message=trim(payload->>'text'),files=payload->'files',priority=payload->>'priority',
        audience=audience_key,targets=chosen,required=(payload->>'required')::boolean,publish=start_at,
        expires=(payload->>'expires')::timestamptz,translations=payload->'translations',modified=now(),version=version+1,
        sent=sent and start_at<=now() and audience=audience_key and targets=chosen
       where id=nid and version=(payload->>'version')::int;
       if not found then raise exception 'Notice changed. Refresh and retry.'; end if;
     end if;
     perform fm_branch.publish_due();
   end if;
 elsif action in ('open','ack') then
   select * into strict n from fm_branch.notices where id=nid and version=(payload->>'version')::int and publish<=now()
    and (expires is null or expires>now()) and (audience in ('all',person.role) or person.id=any(targets));
   insert into fm_branch.receipts as r(notice,version,reader,acknowledged)
    values(n.id,n.version,person.id,case when action='ack' and n.required then now() end)
    on conflict(notice,version,reader) do update set acknowledged=coalesce(r.acknowledged,excluded.acknowledged);
   return '{"ok":true}';
 elsif action<>'list' then raise exception 'Invalid action'; end if;
 if person.role='supervisor' then
   select jsonb_agg(jsonb_build_object('name',s.name,'id',s.id,'role',s.role) order by s.name) into people from fm_branch.staff s;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object(
  'id',b.id,'version',b.version,'author',b.author,'text',b.message,'attachments',b.files,'translations',b.translations,
  'priority',b.priority,'audience',b.audience,'targets',case when person.role='supervisor' then b.targets end,
  'required',b.required,'createdAt',b.publish,'expires',b.expires,'updatedAt',case when b.version>1 then b.modified end,
  'opened',r.opened,'ack',r.acknowledged,'addressed',b.audience in ('all',person.role) or person.id=any(b.targets)
 ) order by b.publish desc),'[]') into result from fm_branch.notices b left join fm_branch.receipts r
 on r.notice=b.id and r.version=b.version and r.reader=person.id
 where person.role='supervisor' or (b.publish<=now() and (b.expires is null or b.expires>now())
 and (b.audience in ('all',person.role) or person.id=any(b.targets)));
 return jsonb_build_object('people',people,'items',result);
end $$;
revoke all on function public.fm_board(text,jsonb) from public,anon;
grant execute on function public.fm_board(text,jsonb) to authenticated;
select cron.schedule('fleet-notices','* * * * *','select fm_branch.publish_due()');
notify pgrst,'reload schema';
commit;
