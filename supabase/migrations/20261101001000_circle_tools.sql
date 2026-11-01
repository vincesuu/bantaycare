-- Additive circle tools. No historical activity is fabricated or backfilled.
create table public.emergency_contacts (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.care_circles(id) on delete cascade,
  name text not null check(length(btrim(name)) between 1 and 100),
  relationship text not null check(length(btrim(relationship)) between 1 and 80),
  phone text not null check(length(phone)<=40 and phone ~ '^[+]?[0-9() .-]+$'
    and length(regexp_replace(phone,'[^0-9]','','g')) between 3 and 15),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default clock_timestamp()
);
create index contacts_circle on public.emergency_contacts(circle_id,name,id);
alter table public.emergency_contacts enable row level security;
revoke all on public.emergency_contacts from public,anon,authenticated;
grant select on public.emergency_contacts to authenticated;
create policy contacts_read on public.emergency_contacts for select to authenticated
  using(private.member_of(circle_id));

create table public.care_activity (
  id bigint generated always as identity primary key,
  circle_id uuid not null references public.care_circles(id) on delete cascade,
  recorded_at timestamptz not null default clock_timestamp(),
  actor_id uuid, -- Historical locator, never a private-profile read or lifetime FK.
  target_id uuid,
  kind text not null check(kind in ('task_created','task_edited','task_completed',
    'task_deleted','recurrence_stopped','handover_created','handover_acknowledged',
    'handover_canceled','caregiver_joined','caregiver_removed')),
  entity_id uuid not null,
  details jsonb not null default '{}'::jsonb
);
create index activity_circle_page on public.care_activity(circle_id,recorded_at desc,id desc);
alter table public.care_activity enable row level security;
revoke all on public.care_activity from public,anon,authenticated;
grant select on public.care_activity to authenticated;
create policy activity_read on public.care_activity for select to authenticated
  using(private.member_of(circle_id));
create function private.guard_activity() returns trigger
language plpgsql set search_path='' as $$
begin
  if tg_op='DELETE' and private.account_cleanup_allowed(old.circle_id) then return old; end if;
  raise exception 'Care activity is immutable.';
end;
$$;
create trigger activity_immutable before update or delete on public.care_activity
for each row execute function private.guard_activity();

create function private.capture_care_activity() returns trigger
language plpgsql security definer set search_path='' as $$
declare target uuid; entity uuid; subject uuid; event text; extra jsonb := '{}';
begin
  if tg_op='DELETE' then target:=old.circle_id; else target:=new.circle_id; end if;
  if private.account_cleanup_allowed(target) then return null; end if;
  if tg_table_name='tasks' then
    if tg_op='DELETE' then event:='task_deleted'; entity:=old.id; extra:=jsonb_build_object('title',old.title);
    else
      entity:=new.id; extra:=jsonb_build_object('title',new.title,'recurring',new.recurrence_id is not null);
      if tg_op='INSERT' then event:='task_created';
      elsif old.completed_at is null and new.completed_at is not null then event:='task_completed';
      elsif (old.title,old.instructions,old.scheduled_at,old.assigned_to) is distinct from
            (new.title,new.instructions,new.scheduled_at,new.assigned_to) then event:='task_edited';
      end if;
    end if;
  elsif tg_table_name='handovers' then
    entity:=new.id; subject:=new.recipient_id;
    if tg_op='INSERT' then event:='handover_created';
    elsif old.acknowledged_at is null and new.acknowledged_at is not null then event:='handover_acknowledged';
    elsif old.canceled_at is null and new.canceled_at is not null then event:='handover_canceled'; end if;
  elsif tg_table_name='task_recurrences' then
    if old.stopped_at is null and new.stopped_at is not null then
      event:='recurrence_stopped'; entity:=new.id; extra:=jsonb_build_object('title',new.title);
    end if;
  elsif tg_table_name='memberships' then
    if tg_op='DELETE' then subject:=old.user_id; event:='caregiver_removed';
    else subject:=new.user_id; event:='caregiver_joined'; end if;
    if not exists(select 1 from public.circle_identities where circle_id=target and user_id=subject and role='caregiver') then return null; end if;
    entity:=subject;
  end if;
  if event is not null then
    insert into public.care_activity(circle_id,actor_id,target_id,kind,entity_id,details)
      values(target,auth.uid(),subject,event,entity,extra);
  end if;
  return null;
end;
$$;
create trigger task_activity after insert or update or delete on public.tasks
for each row execute function private.capture_care_activity();
create trigger handover_activity after insert or update on public.handovers
for each row execute function private.capture_care_activity();
create trigger recurrence_activity after update on public.task_recurrences
for each row execute function private.capture_care_activity();
create trigger membership_activity after insert or delete on public.memberships
for each row execute function private.capture_care_activity();
create trigger contacts_signal after insert or update or delete on public.emergency_contacts
for each row execute function private.signal_circle_change();
-- Each activity source already emits the existing transactional circle signal.
-- Reuse it rather than adding a duplicate revision for every event.
create function private.signal_circle_details() returns trigger
language plpgsql security definer set search_path='' as $$
begin perform private.bump_circle_updates(new.id); return null; end;
$$;
create trigger circle_details_signal after update of about on public.care_circles
for each row execute function private.signal_circle_details();

create function public.save_display_name(p_name text) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); target uuid;
begin
  -- Same profile-before-circle lock order as account deletion. No role parameter.
  perform 1 from public.profiles where id=actor for update;
  if not private.account_active(actor) then raise exception 'Account access is restricted.' using errcode='42501'; end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 100 or p_name !~ '[^[:space:]]' then
    raise exception 'Enter a display name (1-100 characters).'; end if;
  for target in select circle_id from public.memberships where user_id=actor order by circle_id loop
    perform 1 from public.care_circles where id=target for update;
  end loop;
  update public.profiles set display_name=btrim(p_name) where id=actor;
  -- Historical circle identity labels and all care records remain unchanged.
  for target in select circle_id from public.memberships where user_id=actor order by circle_id loop
    perform private.bump_circle_updates(target);
  end loop;
end;
$$;
create function public.save_patient_summary(p_circle_id uuid,p_about text) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.lock_circle_member(p_circle_id);
begin
  if not exists(select 1 from public.care_circles where id=p_circle_id and patient_id=actor) then
    raise exception 'Only the patient owner can edit this summary.' using errcode='42501'; end if;
  if p_about is null or length(p_about)>2000 then raise exception 'Use at most 2000 characters.'; end if;
  update public.care_circles set about=btrim(p_about) where id=p_circle_id;
end;
$$;
create function public.save_emergency_contact(p_circle_id uuid,p_contact_id uuid,p_name text,p_relationship text,p_phone text) returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.lock_circle_member(p_circle_id); result uuid;
begin
  if not exists(select 1 from public.care_circles where id=p_circle_id and patient_id=actor) then
    raise exception 'Only the patient owner can manage contacts.' using errcode='42501'; end if;
  if p_name is null or length(btrim(p_name)) not between 1 and 100 or p_name !~ '[^[:space:]]'
    or p_relationship is null or length(btrim(p_relationship)) not between 1 and 80 or p_relationship !~ '[^[:space:]]'
    or p_phone is null or length(p_phone)>40 or btrim(p_phone) !~ '^[+]?[0-9() .-]+$'
    or length(regexp_replace(p_phone,'[^0-9]','','g')) not between 3 and 15 then
    raise exception 'Enter a name, relationship and valid phone number (3-15 digits).'; end if;
  if p_contact_id is null then
    if (select count(*) from public.emergency_contacts where circle_id=p_circle_id)>=20 then
      raise exception 'Keep at most 20 emergency contacts per circle.'; end if;
    insert into public.emergency_contacts(circle_id,name,relationship,phone)
      values(p_circle_id,btrim(p_name),btrim(p_relationship),btrim(p_phone)) returning id into result;
  else
    update public.emergency_contacts set name=btrim(p_name),relationship=btrim(p_relationship),phone=btrim(p_phone),updated_at=clock_timestamp()
      where id=p_contact_id and circle_id=p_circle_id returning id into result;
    if result is null then raise exception 'This contact is missing. Refresh care data.'; end if;
  end if;
  return result;
end;
$$;
create function public.delete_emergency_contact(p_circle_id uuid,p_contact_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.lock_circle_member(p_circle_id);
begin
  if not exists(select 1 from public.care_circles where id=p_circle_id and patient_id=actor) then
    raise exception 'Only the patient owner can manage contacts.' using errcode='42501'; end if;
  delete from public.emergency_contacts where id=p_contact_id and circle_id=p_circle_id;
  if not found then raise exception 'This contact is missing. Refresh care data.'; end if;
end;
$$;

create function public.read_care_activity(p_circle_id uuid,p_before_at timestamptz default null,p_before_id bigint default null,p_limit integer default 20) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.lock_circle_member(p_circle_id); result jsonb; size integer:=greatest(1,least(coalesce(p_limit,20),50));
begin
  if (p_before_at is null)<>(p_before_id is null) then raise exception 'Use both activity cursor fields.'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',a.id::text,'recorded_at',a.recorded_at,'actor_id',a.actor_id,
    'actor_name',coalesce(i.display_name,case when a.actor_id is null then 'System' else 'Former circle member' end),
    'target_id',a.target_id,'target_name',t.display_name,'kind',a.kind,'entity_id',a.entity_id,'details',a.details)
    order by a.recorded_at desc,a.id desc),'[]') into result
  from (select * from public.care_activity where circle_id=p_circle_id
    and (p_before_at is null or (recorded_at,id)<(p_before_at,p_before_id))
    order by recorded_at desc,id desc limit size+1) a
  left join public.circle_identities i on i.circle_id=a.circle_id and i.user_id=a.actor_id
  left join public.circle_identities t on t.circle_id=a.circle_id and t.user_id=a.target_id;
  return jsonb_build_object('events',result,'page_size',size);
end;
$$;

create function public.verify_care_report_access(p_circle_id uuid) returns void
language plpgsql security definer set search_path='' as $$
declare actor uuid:=private.lock_circle_member(p_circle_id);
begin
  if not exists(select 1 from public.care_circles where id=p_circle_id and patient_id=actor) then
    raise exception 'Only the patient owner can export care reports.' using errcode='42501'; end if;
end;
$$;
create function public.read_care_report(p_circle_id uuid,p_start date,p_end date,p_time_zone text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare data jsonb; start_at timestamptz; end_at timestamptz; task_rows jsonb; handover_rows jsonb; snapshot_rows jsonb;
begin
  perform public.verify_care_report_access(p_circle_id);
  if p_start is null or p_end is null or p_end<p_start or p_end-p_start>365 then
    raise exception 'Choose a reporting period of 1-366 calendar days.'; end if;
  if p_time_zone is null or not exists(select 1 from pg_catalog.pg_timezone_names where name=p_time_zone) then
    raise exception 'Choose a valid schedule time zone.'; end if;
  start_at:=p_start::timestamp at time zone p_time_zone;
  end_at:=(p_end+1)::timestamp at time zone p_time_zone;
  select coalesce(jsonb_agg(to_jsonb(t) order by scheduled_at,id),'[]') into task_rows
    from (select * from public.tasks where circle_id=p_circle_id and scheduled_at>=start_at and scheduled_at<end_at
      order by scheduled_at,id limit 2001) t;
  select coalesce(jsonb_agg(to_jsonb(h) order by sent_at,id),'[]') into handover_rows
    from (select * from public.handovers where circle_id=p_circle_id and sent_at>=start_at and sent_at<end_at
      order by sent_at,id limit 501) h;
  select coalesce(jsonb_agg(to_jsonb(s) order by handover_id,scheduled_at,task_id),'[]') into snapshot_rows
    from (select s.* from public.handover_task_snapshots s join public.handovers h on h.id=s.handover_id and h.circle_id=s.circle_id
      where h.circle_id=p_circle_id and h.sent_at>=start_at and h.sent_at<end_at
      order by s.handover_id,s.scheduled_at,s.task_id limit 10001) s;
  if jsonb_array_length(task_rows)>2000 or jsonb_array_length(handover_rows)>500 or jsonb_array_length(snapshot_rows)>10000
    or length(task_rows::text)+length(handover_rows::text)+length(snapshot_rows::text)>2000000 then
    raise exception 'This report is too large. Choose a shorter period.'; end if;
  select jsonb_build_object('circle',to_jsonb(c),
    'members',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'display_name',p.display_name,'role',p.role) order by p.created_at,p.id),'[]') from public.memberships m join public.profiles p on p.id=m.user_id where m.circle_id=c.id),
    'identities',(select coalesce(jsonb_agg(jsonb_build_object('id',i.user_id,'display_name',i.display_name,'role',i.role) order by i.user_id),'[]') from public.circle_identities i where i.circle_id=c.id))
    into data from public.care_circles c where c.id=p_circle_id;
  -- Include current status only for tasks referred to by these snapshots; never
  -- include emergency contacts, unrelated recurrences, or another circle's rows.
  return jsonb_build_object('verified_at',clock_timestamp(),'start',p_start,'end',p_end,'time_zone',p_time_zone,
    'data',jsonb_build_object('circle',data->'circle','members',data->'members','identities',data->'identities',
      'tasks',task_rows,'handovers',handover_rows,'snapshots',snapshot_rows),
    'snapshot_current_tasks',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'completed_at',t.completed_at)),'[]') from public.tasks t
      where t.circle_id=p_circle_id and exists(select 1 from jsonb_array_elements(snapshot_rows) s where (s->>'task_id')::uuid=t.id)));
end;
$$;

revoke all on function private.guard_activity(),private.capture_care_activity(),private.signal_circle_details() from public,anon,authenticated;
revoke all on function public.save_display_name(text),public.save_patient_summary(uuid,text),
  public.save_emergency_contact(uuid,uuid,text,text,text),public.delete_emergency_contact(uuid,uuid),
  public.read_care_activity(uuid,timestamptz,bigint,integer),public.verify_care_report_access(uuid),
  public.read_care_report(uuid,date,date,text) from public,anon,authenticated;
grant execute on function public.save_display_name(text),public.save_patient_summary(uuid,text),
  public.save_emergency_contact(uuid,uuid,text,text,text),public.delete_emergency_contact(uuid,uuid),
  public.read_care_activity(uuid,timestamptz,bigint,integer),public.verify_care_report_access(uuid),
  public.read_care_report(uuid,date,date,text) to authenticated;

-- Preserve the established circle document, adding encrypted-cache contacts.
create or replace function public.read_care_circle(p_circle_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_member(p_circle_id);
  return (select jsonb_build_object(
    'circle',to_jsonb(c),
    'members',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'display_name',p.display_name,'role',p.role) order by p.created_at,p.id),'[]') from public.memberships m join public.profiles p on p.id=m.user_id where m.circle_id=c.id),
    'identities',(select coalesce(jsonb_agg(jsonb_build_object('id',i.user_id,'display_name',i.display_name,'role',i.role) order by i.user_id),'[]') from public.circle_identities i where i.circle_id=c.id),
    'emergency_contacts',(select coalesce(jsonb_agg(to_jsonb(e) order by e.name,e.id),'[]') from public.emergency_contacts e where e.circle_id=c.id),
    'tasks',(select coalesce(jsonb_agg(to_jsonb(t) order by t.scheduled_at,t.id),'[]') from public.tasks t where t.circle_id=c.id),
    'recurrences',(select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc,r.id),'[]') from public.task_recurrences r where r.circle_id=c.id),
    'handovers',(select coalesce(jsonb_agg(to_jsonb(h) order by h.sent_at desc,h.id),'[]') from public.handovers h where h.circle_id=c.id),
    'snapshots',(select coalesce(jsonb_agg(to_jsonb(s) order by s.scheduled_at,s.task_id),'[]') from public.handover_task_snapshots s where s.circle_id=c.id)
  ) from public.care_circles c where c.id=p_circle_id);
end;
$$;
