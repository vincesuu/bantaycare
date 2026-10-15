-- Additive recurrence support; ordinary tasks and immutable history stay intact.
create table public.task_recurrences (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.care_circles(id),
  title text not null check (length(btrim(title)) between 1 and 200),
  instructions text not null default '' check (length(instructions) <= 5000),
  repeat_kind text not null check (repeat_kind in ('daily','weekdays')),
  weekdays integer[] not null default '{}', -- ISO Monday=1 ... Sunday=7.
  start_date date not null,
  local_time time without time zone not null,
  time_zone text not null,
  end_date date,
  assigned_to uuid,
  created_by uuid not null,
  created_at timestamptz not null default clock_timestamp(),
  generated_through date,
  stopped_by uuid,
  stopped_at timestamptz,
  unique (id,circle_id),
  foreign key (circle_id,assigned_to) references public.circle_identities(circle_id,user_id),
  foreign key (circle_id,created_by) references public.circle_identities(circle_id,user_id),
  foreign key (circle_id,stopped_by) references public.circle_identities(circle_id,user_id),
  check (end_date is null or end_date >= start_date),
  check ((stopped_by is null) = (stopped_at is null)),
  check (array_position(weekdays,null) is null and weekdays <@ array[1,2,3,4,5,6,7]
         and ((repeat_kind='daily' and cardinality(weekdays)=0)
           or (repeat_kind='weekdays' and cardinality(weekdays) between 1 and 7))),
  check (local_time < time '24:00')
);

-- No FK to the live task: deleting an occurrence must never regenerate it.
create table public.task_occurrences (
  recurrence_id uuid not null,
  circle_id uuid not null,
  local_date date not null,
  task_id uuid not null unique,
  primary key (recurrence_id,local_date),
  foreign key (recurrence_id,circle_id) references public.task_recurrences(id,circle_id)
);
alter table public.tasks
  add column recurrence_id uuid,
  add column occurrence_date date,
  add foreign key (recurrence_id,circle_id) references public.task_recurrences(id,circle_id),
  add foreign key (recurrence_id,occurrence_date) references public.task_occurrences(recurrence_id,local_date),
  add constraint task_recurrence_pair check ((recurrence_id is null) = (occurrence_date is null)),
  add constraint task_occurrence_unique unique (recurrence_id,occurrence_date);
alter table public.handover_task_snapshots
  add column recurrence_id uuid,
  add column occurrence_date date;

alter table public.task_recurrences enable row level security;
alter table public.task_occurrences enable row level security;
revoke all on public.task_recurrences, public.task_occurrences from public,anon,authenticated;
grant select on public.task_recurrences, public.task_occurrences to authenticated;
create policy recurrences_read on public.task_recurrences for select to authenticated
  using (private.member_of(circle_id));
create policy occurrences_read on public.task_occurrences for select to authenticated
  using (private.member_of(circle_id));
create trigger recurrences_signal after insert or update or delete on public.task_recurrences
for each row execute function private.signal_circle_change();

-- Internal clock argument is for deterministic database tests. No client grants.
-- Each circle uses the same lock as all care commands and membership removal.
create function private.generate_care_occurrences(target uuid, at_time timestamptz default clock_timestamp())
returns integer language plpgsql security definer set search_path = '' as $$
declare s public.task_recurrences; day date; first_day date; last_day date;
        local_today date; occurrence_id uuid; assignee uuid; inserted integer := 0;
begin
  perform 1 from public.care_circles where id=target for update;
  for s in select * from public.task_recurrences
           where circle_id=target and stopped_at is null order by id for update loop
    local_today := (at_time at time zone s.time_zone)::date;
    first_day := greatest(s.start_date, (s.created_at at time zone s.time_zone)::date,
                          coalesce(s.generated_through+1,s.start_date), local_today-30);
    last_day := least(local_today+35, coalesce(s.end_date,local_today+35));
    if first_day > last_day then continue; end if;
    select m.user_id into assignee from public.memberships m join public.profiles p on p.id=m.user_id
      where m.circle_id=target and m.user_id=s.assigned_to and p.role='caregiver';
    day := first_day;
    while day <= last_day loop
      if s.repeat_kind='daily' or extract(isodow from day)::integer=any(s.weekdays) then
        occurrence_id := null;
        insert into public.task_occurrences(recurrence_id,circle_id,local_date,task_id)
          values(s.id,target,day,gen_random_uuid())
          on conflict (recurrence_id,local_date) do nothing returning task_id into occurrence_id;
        if occurrence_id is not null then
          -- Postgres converts wall time using the stored IANA zone. For DST
          -- gaps/folds it prefers the standard-time offset: gaps shift forward,
          -- folds use the later standard-time occurrence; only one task/day.
          insert into public.tasks(id,circle_id,title,instructions,scheduled_at,assigned_to,
                                   created_by,updated_by,recurrence_id,occurrence_date)
            values(occurrence_id,target,s.title,s.instructions,
              (day+s.local_time) at time zone s.time_zone,assignee,s.created_by,s.created_by,s.id,day);
          inserted := inserted+1;
        end if;
      end if;
      day := day+1;
    end loop;
    update public.task_recurrences set generated_through=last_day where id=s.id;
  end loop;
  return inserted;
end;
$$;

create function public.create_recurring_care_task(p_circle_id uuid,p_title text,p_instructions text,
  p_repeat_kind text,p_weekdays integer[],p_start_date date,p_local_time time without time zone,
  p_time_zone text,p_end_date date,p_assigned_to uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id); result uuid;
begin
  if p_time_zone is null or not exists(select 1 from pg_catalog.pg_timezone_names where name=p_time_zone) then
    raise exception 'Choose a valid IANA schedule time zone.';
  end if;
  if p_title is null or length(btrim(p_title)) not between 1 and 200
     or p_instructions is null or length(p_instructions)>5000
     or p_start_date is null or p_local_time is null or p_local_time >= time '24:00'
     or p_repeat_kind is null or p_repeat_kind not in ('daily','weekdays')
     or p_weekdays is null or array_position(p_weekdays,null) is not null
     or not p_weekdays <@ array[1,2,3,4,5,6,7]
     or (p_repeat_kind='weekdays' and cardinality(p_weekdays) not between 1 and 7)
     or (p_repeat_kind='daily' and cardinality(p_weekdays)<>0)
     or (p_end_date is not null and p_end_date<p_start_date) then
    raise exception 'Check the title, repeat days, start/end dates, and local time.';
  end if;
  if not exists(select 1 from public.memberships m join public.profiles p on p.id=m.user_id
    where m.circle_id=p_circle_id and m.user_id=p_assigned_to and p.role='caregiver') then
    raise exception 'Assign a caregiver who belongs to this care circle.';
  end if;
  insert into public.task_recurrences(circle_id,title,instructions,repeat_kind,weekdays,
    start_date,local_time,time_zone,end_date,assigned_to,created_by)
    values(p_circle_id,btrim(p_title),btrim(p_instructions),p_repeat_kind,
      array(select distinct unnest(p_weekdays) order by 1),p_start_date,p_local_time,
      p_time_zone,p_end_date,p_assigned_to,actor) returning id into result;
  perform private.generate_care_occurrences(p_circle_id);
  return result;
end;
$$;

create function public.stop_recurring_care_task(p_circle_id uuid,p_recurrence_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id); cutoff timestamptz := clock_timestamp();
begin
  update public.task_recurrences set stopped_by=actor,stopped_at=cutoff
    where id=p_recurrence_id and circle_id=p_circle_id and stopped_at is null;
  if not found then raise exception 'This repeating schedule is missing or already stopped. Refresh care data.'; end if;
  delete from public.tasks where circle_id=p_circle_id and recurrence_id=p_recurrence_id
    and completed_at is null and scheduled_at>cutoff;
  -- The ledger, completed/past tasks, and all immutable snapshots remain.
end;
$$;

-- An explicit sync command keeps the existing read RPC read-only/STABLE.
create function public.sync_care_circle(p_circle_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  perform private.lock_circle_member(p_circle_id);
  perform private.generate_care_occurrences(p_circle_id);
  return public.read_care_circle(p_circle_id);
end;
$$;

-- Optional admin-only hourly Cron entry point; never callable by app clients.
create function private.generate_all_care_occurrences() returns integer
language plpgsql security definer set search_path = '' as $$
declare target uuid; total integer := 0;
begin
  for target in select distinct circle_id from public.task_recurrences
    where stopped_at is null order by circle_id loop
    total := total+private.generate_care_occurrences(target);
  end loop;
  return total;
end;
$$;

-- Clear the template assignment permanently on removal, even if the caregiver
-- later rejoins. Generation also checks live membership on every batch.
create function private.unassign_removed_recurrences() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.task_recurrences set assigned_to=null
    where circle_id=old.circle_id and assigned_to=old.user_id;
  return null;
end;
$$;
create trigger membership_recurrence_unassign after delete on public.memberships
for each row execute function private.unassign_removed_recurrences();

create or replace function public.read_care_circle(p_circle_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_member(p_circle_id);
  return (select jsonb_build_object(
    'circle',to_jsonb(c),
    'members',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'display_name',p.display_name,'role',p.role) order by p.created_at,p.id),'[]') from public.memberships m join public.profiles p on p.id=m.user_id where m.circle_id=c.id),
    'identities',(select coalesce(jsonb_agg(jsonb_build_object('id',i.user_id,'display_name',i.display_name,'role',i.role) order by i.user_id),'[]') from public.circle_identities i where i.circle_id=c.id),
    'tasks',(select coalesce(jsonb_agg(to_jsonb(t) order by t.scheduled_at,t.id),'[]') from public.tasks t where t.circle_id=c.id),
    'recurrences',(select coalesce(jsonb_agg(to_jsonb(r) order by r.created_at desc,r.id),'[]') from public.task_recurrences r where r.circle_id=c.id),
    'handovers',(select coalesce(jsonb_agg(to_jsonb(h) order by h.sent_at desc,h.id),'[]') from public.handovers h where h.circle_id=c.id),
    'snapshots',(select coalesce(jsonb_agg(to_jsonb(s) order by s.scheduled_at,s.task_id),'[]') from public.handover_task_snapshots s where s.circle_id=c.id)
  ) from public.care_circles c where c.id=p_circle_id);
end;
$$;

create or replace function public.send_care_handover(p_circle_id uuid,p_recipient_id uuid,p_note text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id); result uuid;
begin
  if not exists(select 1 from public.profiles where id=actor and role='caregiver') or actor=p_recipient_id
     or not exists(select 1 from public.memberships m join public.profiles p on p.id=m.user_id
       where m.circle_id=p_circle_id and m.user_id=p_recipient_id and p.role='caregiver') then
    raise exception 'A caregiver must choose a different caregiver in this care circle.' using errcode='42501';
  end if;
  insert into public.handovers(circle_id,sender_id,recipient_id,note)
    values(p_circle_id,actor,p_recipient_id,btrim(p_note)) returning id into result;
  insert into public.handover_task_snapshots(handover_id,circle_id,task_id,title,instructions,
    scheduled_at,assigned_to,recurrence_id,occurrence_date)
    select result,circle_id,id,title,instructions,scheduled_at,assigned_to,recurrence_id,occurrence_date
    from public.tasks where circle_id=p_circle_id and completed_at is null;
  return result;
end;
$$;

revoke all on function private.generate_care_occurrences(uuid,timestamptz),
  private.generate_all_care_occurrences(),private.unassign_removed_recurrences()
  from public,anon,authenticated;
revoke all on function public.create_recurring_care_task(uuid,text,text,text,integer[],date,time without time zone,text,date,uuid),
  public.stop_recurring_care_task(uuid,uuid),public.sync_care_circle(uuid) from public,anon,authenticated;
grant execute on function public.create_recurring_care_task(uuid,text,text,text,integer[],date,time without time zone,text,date,uuid),
  public.stop_recurring_care_task(uuid,uuid),public.sync_care_circle(uuid) to authenticated;
