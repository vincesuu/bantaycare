-- Account deletion is a server-controlled, retryable lifecycle. No Auth users
-- are deleted by this migration. Deploy the authenticated functions/finalizer.
alter table public.profiles
  add column auth_user_id uuid unique references auth.users(id) on delete set null,
  add column deleted_at timestamptz;
update public.profiles set auth_user_id=id;
alter table public.profiles drop constraint profiles_id_fkey;
-- IDs remain stable for retained caregiver history, without retaining an Auth
-- account. Patient profiles are removed with their owned circle at finalization.
create or replace function private.create_profile() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if new.raw_user_meta_data->>'role' not in ('patient','caregiver')
     or coalesce(length(btrim(new.raw_user_meta_data->>'display_name')),0) not between 1 and 100 then
    raise exception 'A display name and patient/caregiver role are required.';
  end if;
  insert into public.profiles(id,auth_user_id,display_name,role)
    values(new.id,new.id,btrim(new.raw_user_meta_data->>'display_name'),new.raw_user_meta_data->>'role');
  return new;
end;
$$;

create table public.account_deletions (
  user_id uuid primary key, -- Deliberately survives profile/Auth cleanup.
  request_id uuid not null unique default gen_random_uuid(),
  role text not null check(role in ('patient','caregiver')),
  status text not null check(status in ('pending','canceled','finalizing','completed')),
  requested_at timestamptz not null,
  delete_after timestamptz not null,
  canceled_at timestamptz,
  database_cleaned_at timestamptz,
  completed_at timestamptz,
  last_attempt_at timestamptz,
  last_failure text check(last_failure in ('database_cleanup_failed','auth_cleanup_failed','completion_check_failed')),
  check(delete_after=requested_at+interval '168 hours'),
  check((status='canceled')=(canceled_at is not null)),
  check((status='completed')=(completed_at is not null)),
  check(status<>'completed' or database_cleaned_at is not null)
);
alter table public.account_deletions enable row level security;
revoke all on public.account_deletions from public,anon,authenticated;

create table public.account_status_updates (
  user_id uuid primary key,
  restricted boolean not null,
  revision bigint not null default 1
);
alter table public.account_status_updates enable row level security;
revoke all on public.account_status_updates from public,anon,authenticated;
grant select on public.account_status_updates to authenticated;
create policy own_account_status on public.account_status_updates for select to authenticated
using(user_id=(select auth.uid()));
create function private.signal_account_status() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  insert into public.account_status_updates as s(user_id,restricted)
    values(new.user_id,new.status in ('pending','finalizing','completed'))
    on conflict(user_id) do update set restricted=excluded.restricted,revision=s.revision+1;
  return null;
end;
$$;
create trigger account_deletion_signal after insert or update on public.account_deletions
for each row execute function private.signal_account_status();
do $$ begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
    and schemaname='public' and tablename='account_status_updates') then
    alter publication supabase_realtime add table public.account_status_updates;
  end if;
end $$;

create function private.account_active(target uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.profiles where id=target and auth_user_id=target and deleted_at is null)
    and not exists(select 1 from public.account_deletions where user_id=target and status in ('pending','finalizing','completed'));
$$;
create or replace function private.member_of(target uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select private.account_active(auth.uid()) and exists(
    select 1 from public.memberships m join public.care_circles c on c.id=m.circle_id
    where m.circle_id=target and m.user_id=auth.uid() and private.account_active(c.patient_id));
$$;
create function private.current_account_active() returns boolean
language sql stable security definer set search_path='' as $$
  select private.account_active(auth.uid());
$$;
create or replace function private.shares_circle(target uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select private.account_active(auth.uid())
    and exists(select 1 from public.profiles where id=target and deleted_at is null)
    and (target=auth.uid() or exists(select 1 from public.memberships a join public.memberships b using(circle_id)
      where a.user_id=auth.uid() and b.user_id=target and private.member_of(a.circle_id)));
$$;
create function private.lock_active_account() returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid := auth.uid();
begin
  perform 1 from public.profiles where id=actor for key share;
  if not private.account_active(actor) then
    raise exception 'Account access is restricted. Open Account deletion to check your status.' using errcode='42501';
  end if;
  return actor;
end;
$$;
create or replace function private.lock_circle_member(target uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid := private.lock_active_account();
begin
  perform 1 from public.care_circles where id=target for update;
  perform private.require_member(target); -- Recheck suspension after the lock.
  perform 1 from public.memberships where circle_id=target and user_id=actor for key share;
  if not found then raise exception 'You do not have access to this care circle.' using errcode='42501'; end if;
  return actor;
end;
$$;
create or replace function private.bump_circle_updates(target uuid) returns void
language sql security definer set search_path='' as $$
  insert into public.care_circle_updates as s(circle_id,user_id,revision,is_member)
    select m.circle_id,m.user_id,1,private.account_active(c.patient_id) and private.account_active(m.user_id)
    from public.memberships m join public.care_circles c on c.id=m.circle_id
    where m.circle_id=target order by m.user_id
    on conflict(circle_id,user_id) do update set revision=s.revision+1,is_member=excluded.is_member;
$$;
drop policy own_circle_updates on public.care_circle_updates;
create policy own_circle_updates on public.care_circle_updates for select to authenticated
using(user_id=(select auth.uid()) and private.current_account_active()
  and (not is_member or private.member_of(circle_id)));

-- A suspended owner's circle must not generate tasks through the optional job.
create or replace function private.generate_care_occurrences(target uuid,at_time timestamptz default clock_timestamp()) returns integer
language plpgsql security definer set search_path='' as $$
declare s public.task_recurrences; day date; first_day date; last_day date;
        local_today date; occurrence_id uuid; assignee uuid; inserted integer := 0;
begin
  perform 1 from public.care_circles where id=target for update;
  if not exists(select 1 from public.care_circles where id=target and private.account_active(patient_id)) then return 0; end if;
  for s in select * from public.task_recurrences
           where circle_id=target and stopped_at is null order by id for update loop
    local_today := (at_time at time zone s.time_zone)::date;
    first_day := greatest(s.start_date,(s.created_at at time zone s.time_zone)::date,
                         coalesce(s.generated_through+1,s.start_date),local_today-30);
    last_day := least(local_today+35,coalesce(s.end_date,local_today+35));
    if first_day>last_day then continue; end if;
    select m.user_id into assignee from public.memberships m join public.profiles p on p.id=m.user_id
      where m.circle_id=target and m.user_id=s.assigned_to and p.role='caregiver'
        and private.account_active(m.user_id);
    day := first_day;
    while day<=last_day loop
      if s.repeat_kind='daily' or extract(isodow from day)::integer=any(s.weekdays) then
        occurrence_id := null;
        insert into public.task_occurrences(recurrence_id,circle_id,local_date,task_id)
          values(s.id,target,day,gen_random_uuid()) on conflict(recurrence_id,local_date)
          do nothing returning task_id into occurrence_id;
        if occurrence_id is not null then
          insert into public.tasks(id,circle_id,title,instructions,scheduled_at,assigned_to,
                                   created_by,updated_by,recurrence_id,occurrence_date)
            values(occurrence_id,target,s.title,s.instructions,(day+s.local_time) at time zone s.time_zone,
                   assignee,s.created_by,s.created_by,s.id,day);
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

create or replace function public.create_care_circle(p_about text default '') returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid := private.lock_active_account(); result uuid;
begin
  if not exists(select 1 from public.profiles where id=actor and role='patient') then
    raise exception 'Only a patient account can create its own care circle.' using errcode='42501';
  end if;
  insert into public.care_circles(patient_id,about) values(actor,btrim(p_about)) returning id into result;
  insert into public.memberships(circle_id,user_id) values(result,actor);
  return result;
end;
$$;
create or replace function public.redeem_circle_invite(p_code text) returns uuid
language plpgsql security definer set search_path='' as $$
declare actor uuid := private.lock_active_account(); invitation public.circle_invites;
begin
  if not exists(select 1 from public.profiles where id=actor and role='caregiver') then
    raise exception 'Sign in with a caregiver account to join a circle.' using errcode='42501';
  end if;
  if p_code is null or btrim(p_code) !~ '^[a-fA-F0-9]{32}$' then raise exception 'Invite code is invalid, expired, or already used.'; end if;
  select * into invitation from public.circle_invites
    where code_hash=encode(extensions.digest(lower(btrim(p_code)),'sha256'),'hex');
  if not found then raise exception 'Invite code is invalid, expired, or already used.'; end if;
  -- Circle before invite: finalization deletes invites under the circle lock.
  perform 1 from public.care_circles where id=invitation.circle_id for update;
  if not exists(select 1 from public.care_circles where id=invitation.circle_id and private.account_active(patient_id)) then
    raise exception 'This care circle is unavailable.' using errcode='42501';
  end if;
  select * into invitation from public.circle_invites where id=invitation.id for update;
  if not found or invitation.redeemed_at is not null or invitation.expires_at<=clock_timestamp() then
    raise exception 'Invite code is invalid, expired, or already used.';
  end if;
  if exists(select 1 from public.memberships where circle_id=invitation.circle_id and user_id=actor) then
    raise exception 'You already belong to this care circle. This code has not been used.';
  end if;
  insert into public.memberships(circle_id,user_id) values(invitation.circle_id,actor);
  update public.circle_invites set redeemed_by=actor,redeemed_at=clock_timestamp() where id=invitation.id;
  return invitation.circle_id;
end;
$$;

create function private.deletion_status(target uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select coalesce((select jsonb_build_object('status',status,'role',role,'requested_at',requested_at,
    'delete_after',delete_after,'server_now',clock_timestamp(),
    'can_cancel',status='pending' and clock_timestamp()<delete_after,
    'retry_pending',last_failure is not null,'completed_at',completed_at)
    from public.account_deletions where user_id=target),
    jsonb_build_object('status','active','role',(select role from public.profiles where id=target),
      'server_now',clock_timestamp(),'can_cancel',false,'retry_pending',false));
$$;
create function public.get_account_deletion_status() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if auth.uid() is null then raise exception 'Sign in to check deletion status.' using errcode='42501'; end if;
  return private.deletion_status(auth.uid());
end;
$$;

-- Only the server endpoint can request deletion, after verifying password online.
create function public.request_account_deletion(p_user_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare account public.profiles; existing public.account_deletions; target uuid; stamp timestamptz := clock_timestamp();
begin
  select * into account from public.profiles where id=p_user_id for update;
  if not found or account.auth_user_id is null or account.deleted_at is not null then
    raise exception 'This account is unavailable.' using errcode='42501';
  end if;
  select * into existing from public.account_deletions where user_id=p_user_id for update;
  if found and existing.status in ('pending','finalizing','completed') then return private.deletion_status(p_user_id); end if;
  insert into public.account_deletions(user_id,role,status,requested_at,delete_after)
    values(p_user_id,account.role,'pending',stamp,stamp+interval '168 hours')
    on conflict(user_id) do update set request_id=gen_random_uuid(),status='pending',requested_at=stamp,
      delete_after=stamp+interval '168 hours',canceled_at=null,database_cleaned_at=null,completed_at=null,last_failure=null,last_attempt_at=null;
  for target in select circle_id from public.memberships where user_id=p_user_id
    union select id from public.care_circles where patient_id=p_user_id order by 1 loop
    perform 1 from public.care_circles where id=target for update;
    if account.role='caregiver' then
      update public.tasks set assigned_to=null,updated_by=p_user_id,updated_at=clock_timestamp()
        where circle_id=target and assigned_to=p_user_id and completed_at is null;
      delete from public.memberships where circle_id=target and user_id=p_user_id;
    else
      perform private.bump_circle_updates(target); -- false tombstones while keeping memberships.
    end if;
  end loop;
  return private.deletion_status(p_user_id);
end;
$$;
create function public.cancel_account_deletion() returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid := auth.uid(); job public.account_deletions; target uuid;
begin
  perform 1 from public.profiles where id=actor and auth_user_id=actor and deleted_at is null for update;
  if not found then raise exception 'This account cannot be restored. Refresh deletion status.' using errcode='42501'; end if;
  select * into job from public.account_deletions where user_id=actor for update;
  if actor is null or not found or job.status<>'pending' or clock_timestamp()>=job.delete_after then
    raise exception 'The cancellation period has ended or this request is no longer pending.' using errcode='42501';
  end if;
  update public.account_deletions set status='canceled',canceled_at=clock_timestamp(),last_failure=null where user_id=actor;
  -- Caregiver memberships/assignments are NEVER restored by cancellation.
  for target in select circle_id from public.memberships where user_id=actor order by circle_id loop
    perform 1 from public.care_circles where id=target for update;
    perform private.bump_circle_updates(target);
  end loop;
  return private.deletion_status(actor);
end;
$$;

-- A transaction-scoped capability created only by the service-only finalizer.
-- Unlike a session GUC, a normal user cannot forge it with set_config().
create table private.account_cleanup_context (
  transaction_id bigint not null,
  backend_id integer not null,
  circle_id uuid not null,
  primary key(transaction_id,backend_id,circle_id)
);
revoke all on private.account_cleanup_context from public,anon,authenticated;
create function private.account_cleanup_allowed(target uuid) returns boolean
language sql security definer set search_path='' as $$
  select exists(select 1 from private.account_cleanup_context
    where transaction_id=txid_current() and backend_id=pg_backend_pid() and circle_id=target);
$$;
create or replace function private.guard_snapshot() returns trigger
language plpgsql set search_path='' as $$
begin
  if tg_op='DELETE' and private.account_cleanup_allowed(old.circle_id) then return old; end if;
  raise exception 'Task snapshots are immutable.';
end;
$$;
create or replace function private.guard_task_deletion() returns trigger
language plpgsql set search_path='' as $$
begin
  if private.account_cleanup_allowed(old.circle_id) then return old; end if;
  if old.completed_at is not null then raise exception 'Completed tasks cannot be deleted.'; end if;
  return old;
end;
$$;
create or replace function private.guard_handover() returns trigger
language plpgsql set search_path='' as $$
begin
  if tg_op='DELETE' and private.account_cleanup_allowed(old.circle_id) then return old; end if;
  if tg_op='DELETE' then raise exception 'Handover history cannot be deleted.'; end if;
  if (to_jsonb(new)-'acknowledged_by'-'acknowledged_at'-'canceled_by'-'canceled_at'-'cancellation_reason')
     is distinct from (to_jsonb(old)-'acknowledged_by'-'acknowledged_at'-'canceled_by'-'canceled_at'-'cancellation_reason') then
    raise exception 'Handover contents are immutable.';
  end if;
  if old.acknowledged_at is not null or old.canceled_at is not null then raise exception 'A resolved handover cannot be changed again.'; end if;
  if new.canceled_by is not null or new.canceled_at is not null or new.cancellation_reason is not null then
    if new.canceled_by is distinct from auth.uid() or new.canceled_by is distinct from old.sender_id
       or new.canceled_at is null or new.cancellation_reason is null
       or length(btrim(new.cancellation_reason)) not between 1 and 2000
       or new.cancellation_reason !~ '[^[:space:]]'
       or new.acknowledged_by is not null or new.acknowledged_at is not null or not private.member_of(old.circle_id) then
      raise exception 'Only the member sender can cancel an awaiting handover with a reason.';
    end if;
  elsif new.acknowledged_by is distinct from auth.uid() or new.acknowledged_by is distinct from old.recipient_id
     or new.acknowledged_at is null or not private.member_of(old.circle_id) then raise exception 'Only the recipient can acknowledge once.';
  end if;
  return new;
end;
$$;

create function public.list_due_account_deletions(p_limit integer default 20) returns jsonb
language sql security definer set search_path='' as $$
  select coalesce(jsonb_agg(to_jsonb(j)),'[]') from (
    select user_id,request_id from public.account_deletions
    where status in ('pending','finalizing') and delete_after<=clock_timestamp()
    order by last_attempt_at nulls first,delete_after,user_id limit greatest(1,least(coalesce(p_limit,20),100))) j;
$$;
create function public.prepare_account_finalization(p_user_id uuid,p_request_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare job public.account_deletions; target uuid;
begin
  perform 1 from public.profiles where id=p_user_id for update;
  select * into job from public.account_deletions where user_id=p_user_id for update;
  if not found or job.request_id<>p_request_id or job.status not in ('pending','finalizing')
     or clock_timestamp()<job.delete_after then return jsonb_build_object('ready',false); end if;
  update public.account_deletions set last_attempt_at=clock_timestamp() where user_id=p_user_id;
  if job.database_cleaned_at is not null then return jsonb_build_object('ready',true); end if;
  update public.account_deletions set status='finalizing',last_failure=null where user_id=p_user_id;
  if job.role='patient' then
    for target in select id from public.care_circles where patient_id=p_user_id order by id loop
      perform 1 from public.care_circles where id=target for update;
      insert into private.account_cleanup_context values(txid_current(),pg_backend_pid(),target);
      delete from public.handover_task_snapshots where circle_id=target;
      delete from public.handovers where circle_id=target;
      delete from public.tasks where circle_id=target;
      delete from public.task_occurrences where circle_id=target;
      delete from public.task_recurrences where circle_id=target;
      delete from public.circle_invites where circle_id=target;
      delete from public.memberships where circle_id=target;
      delete from public.care_circle_updates where circle_id=target;
      delete from public.circle_identities where circle_id=target;
      delete from public.care_circles where id=target;
      delete from private.account_cleanup_context where circle_id=target and transaction_id=txid_current() and backend_id=pg_backend_pid();
    end loop;
    delete from public.profiles where id=p_user_id;
  else
    for target in select circle_id from public.circle_identities where user_id=p_user_id order by circle_id loop
      perform 1 from public.care_circles where id=target for update;
      update public.circle_identities set display_name='Deleted caregiver' where circle_id=target and user_id=p_user_id;
      perform private.bump_circle_updates(target);
    end loop;
    update public.profiles set display_name='Deleted caregiver',deleted_at=clock_timestamp() where id=p_user_id;
  end if;
  update public.account_deletions set database_cleaned_at=clock_timestamp() where user_id=p_user_id;
  return jsonb_build_object('ready',true);
end;
$$;
create function public.complete_account_finalization(p_user_id uuid,p_request_id uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare job public.account_deletions;
begin
  perform 1 from public.profiles where id=p_user_id for update;
  select * into job from public.account_deletions where user_id=p_user_id for update;
  if not found or job.request_id<>p_request_id then return false; end if;
  if job.status='completed' then return true; end if;
  if job.status<>'finalizing' or job.database_cleaned_at is null
     or exists(select 1 from auth.users where id=p_user_id) then return false; end if;
  update public.account_deletions set status='completed',completed_at=clock_timestamp(),last_failure=null where user_id=p_user_id;
  return true;
end;
$$;
create function public.record_account_deletion_failure(p_user_id uuid,p_request_id uuid,p_failure text) returns void
language sql security definer set search_path='' as $$
  update public.account_deletions set last_failure=p_failure,last_attempt_at=clock_timestamp()
    where user_id=p_user_id and request_id=p_request_id and status in ('pending','finalizing');
$$;

revoke all on function private.account_active(uuid),private.lock_active_account(),private.deletion_status(uuid),
  private.current_account_active(),private.signal_account_status(),private.account_cleanup_allowed(uuid),private.generate_care_occurrences(uuid,timestamptz)
  from public,anon,authenticated;
grant execute on function private.current_account_active() to authenticated; -- Own policy state only.
revoke all on function public.get_account_deletion_status(),public.cancel_account_deletion() from public,anon,authenticated;
grant execute on function public.get_account_deletion_status(),public.cancel_account_deletion() to authenticated;
revoke all on function public.request_account_deletion(uuid),public.list_due_account_deletions(integer),
  public.prepare_account_finalization(uuid,uuid),public.complete_account_finalization(uuid,uuid),
  public.record_account_deletion_failure(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.request_account_deletion(uuid),public.list_due_account_deletions(integer),
  public.prepare_account_finalization(uuid,uuid),public.complete_account_finalization(uuid,uuid),
  public.record_account_deletion_failure(uuid,uuid,text) to service_role;
