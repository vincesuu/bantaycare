-- Caregiver removal is additive. Original notes, snapshots and action IDs stay intact.
-- Historical identity is circle-scoped display information, never a private profile.
create table public.circle_identities (
  circle_id uuid not null references public.care_circles(id),
  user_id uuid not null references public.profiles(id),
  display_name text not null,
  role text not null check (role in ('patient', 'caregiver')),
  primary key (circle_id, user_id)
);
alter table public.circle_identities enable row level security;
revoke all on public.circle_identities from public, anon, authenticated;
grant select on public.circle_identities to authenticated;
create policy circle_identities_read on public.circle_identities
for select to authenticated using (private.member_of(circle_id));

-- Include previously retained snapshot identities, even if no live task uses them.
insert into public.circle_identities(circle_id, user_id, display_name, role)
select refs.circle_id, p.id, p.display_name, p.role from (
  select circle_id, user_id from public.memberships
  union select circle_id, assigned_to from public.tasks
  union select circle_id, created_by from public.tasks
  union select circle_id, updated_by from public.tasks
  union select circle_id, completed_by from public.tasks
  union select circle_id, sender_id from public.handovers
  union select circle_id, recipient_id from public.handovers
  union select circle_id, acknowledged_by from public.handovers
  union select circle_id, canceled_by from public.handovers
  union select circle_id, assigned_to from public.handover_task_snapshots
) refs join public.profiles p on p.id = refs.user_id;

create function private.capture_circle_identity() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.circle_identities(circle_id, user_id, display_name, role)
    select new.circle_id, id, display_name, role from public.profiles where id = new.user_id
  on conflict (circle_id, user_id) do nothing;
  return new;
end;
$$;
create trigger membership_identity before insert on public.memberships
for each row execute function private.capture_circle_identity();

-- A live membership no longer owns the lifetime of completed records/history.
alter table public.tasks
  alter column assigned_to drop not null,
  drop constraint tasks_circle_id_assigned_to_fkey,
  drop constraint tasks_circle_id_created_by_fkey,
  drop constraint tasks_circle_id_updated_by_fkey,
  drop constraint tasks_circle_id_completed_by_fkey,
  add foreign key (circle_id, assigned_to) references public.circle_identities(circle_id, user_id),
  add foreign key (circle_id, created_by) references public.circle_identities(circle_id, user_id),
  add foreign key (circle_id, updated_by) references public.circle_identities(circle_id, user_id),
  add foreign key (circle_id, completed_by) references public.circle_identities(circle_id, user_id);
alter table public.handovers
  drop constraint handovers_circle_id_sender_id_fkey,
  drop constraint handovers_circle_id_recipient_id_fkey,
  drop constraint handovers_circle_id_acknowledged_by_fkey,
  add foreign key (circle_id, sender_id) references public.circle_identities(circle_id, user_id),
  add foreign key (circle_id, recipient_id) references public.circle_identities(circle_id, user_id),
  add foreign key (circle_id, acknowledged_by) references public.circle_identities(circle_id, user_id);
alter table public.handover_task_snapshots
  alter column assigned_to drop not null,
  drop constraint handover_task_snapshots_assigned_to_fkey,
  add foreign key (circle_id, assigned_to) references public.circle_identities(circle_id, user_id);

-- Every circle command takes this lock BEFORE checking/using mutable membership.
-- A writer already holding it commits before removal; a waiting writer rechecks
-- membership after removal commits. No historical FK can substitute for access.
create function private.lock_circle_member(target uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.require_member(target);
begin
  perform 1 from public.care_circles where id = target for update;
  perform 1 from public.memberships where circle_id = target and user_id = actor for key share;
  if not found then
    raise exception 'You do not have access to this care circle.' using errcode = '42501';
  end if;
  return actor;
end;
$$;
revoke all on function private.capture_circle_identity(), private.lock_circle_member(uuid)
  from public, anon, authenticated;

create function public.remove_circle_caregiver(p_circle_id uuid, p_caregiver_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id);
begin
  if not exists (select 1 from public.care_circles where id = p_circle_id and patient_id = actor) then
    raise exception 'Only this circle''s patient owner can remove a caregiver.' using errcode = '42501';
  end if;
  if p_caregiver_id = actor then
    raise exception 'The patient owner cannot be removed.' using errcode = '42501';
  end if;
  perform 1 from public.memberships m join public.profiles p on p.id = m.user_id
    where m.circle_id = p_circle_id and m.user_id = p_caregiver_id and p.role = 'caregiver'
    for update of m;
  if not found then
    raise exception 'This caregiver is no longer a member. Refresh care data.';
  end if;
  update public.tasks set assigned_to = null, updated_by = actor, updated_at = clock_timestamp()
    where circle_id = p_circle_id and assigned_to = p_caregiver_id and completed_at is null;
  delete from public.memberships where circle_id = p_circle_id and user_id = p_caregiver_id;
  -- Existing task/membership triggers notify remaining members and emit the
  -- removed user's own revocation tombstone. Other circles are untouched.
end;
$$;
revoke all on function public.remove_circle_caregiver(uuid, uuid) from public, anon, authenticated;
grant execute on function public.remove_circle_caregiver(uuid, uuid) to authenticated;

-- No profile-policy expansion: members get minimal historical display identity
-- only for this circle. Removed users cannot read it or any of its care records.
create or replace function public.read_care_circle(p_circle_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_member(p_circle_id);
  return (select jsonb_build_object(
    'circle', to_jsonb(c),
    'members', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'display_name', p.display_name, 'role', p.role) order by p.created_at,p.id),'[]') from public.memberships m join public.profiles p on p.id=m.user_id where m.circle_id=c.id),
    'identities', (select coalesce(jsonb_agg(jsonb_build_object('id', i.user_id, 'display_name', i.display_name, 'role', i.role) order by i.user_id),'[]') from public.circle_identities i where i.circle_id=c.id),
    'tasks', (select coalesce(jsonb_agg(to_jsonb(t) order by t.scheduled_at,t.id),'[]') from public.tasks t where t.circle_id=c.id),
    'handovers', (select coalesce(jsonb_agg(to_jsonb(h) order by h.sent_at desc,h.id),'[]') from public.handovers h where h.circle_id=c.id),
    'snapshots', (select coalesce(jsonb_agg(to_jsonb(s) order by s.scheduled_at,s.task_id),'[]') from public.handover_task_snapshots s where s.circle_id=c.id)
  ) from public.care_circles c where c.id=p_circle_id);
end;
$$;

-- Replace command definitions here; never edit migrations already deployed.
create or replace function public.create_circle_invite(p_circle_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id); code text; expiry timestamptz := now() + interval '24 hours';
begin
  if not exists(select 1 from public.care_circles where id = p_circle_id and patient_id = actor) then
    raise exception 'Only this circle''s patient can invite caregivers.' using errcode = '42501';
  end if;
  code := encode(extensions.gen_random_bytes(16), 'hex');
  insert into public.circle_invites(circle_id,code_hash,created_by,expires_at)
    values(p_circle_id,encode(extensions.digest(code,'sha256'),'hex'),actor,expiry);
  return jsonb_build_object('code',code,'expires_at',expiry);
end;
$$;

create or replace function public.save_care_task(p_circle_id uuid, p_task_id uuid, p_title text,
  p_instructions text, p_scheduled_at timestamptz, p_assigned_to uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id); result uuid;
begin
  -- Serialize task changes and snapshot creation for a coherent pending-task snapshot.
  perform 1 from public.care_circles where id = p_circle_id for update;
  if not exists(select 1 from public.memberships m join public.profiles p on p.id = m.user_id
    where m.circle_id = p_circle_id and m.user_id = p_assigned_to and p.role = 'caregiver') then
    raise exception 'Assign a caregiver who belongs to this care circle.';
  end if;
  if p_task_id is null then
    insert into public.tasks(circle_id,title,instructions,scheduled_at,assigned_to,created_by,updated_by)
      values(p_circle_id,btrim(p_title),btrim(p_instructions),p_scheduled_at,p_assigned_to,actor,actor)
      returning id into result;
  else
    update public.tasks set title=btrim(p_title),instructions=btrim(p_instructions),scheduled_at=p_scheduled_at,
      assigned_to=p_assigned_to,updated_by=actor,updated_at=clock_timestamp()
      where id=p_task_id and circle_id=p_circle_id and completed_at is null returning id into result;
    if result is null then raise exception 'This task is missing or already complete. Refresh your care data.'; end if;
  end if;
  return result;
end;
$$;

create or replace function public.complete_care_task(p_circle_id uuid, p_task_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id);
begin
  perform 1 from public.care_circles where id = p_circle_id for update;
  if not exists(select 1 from public.profiles where id=actor and role='caregiver') then
    raise exception 'Only a caregiver can complete a task.' using errcode='42501';
  end if;
  update public.tasks set completed_by=actor,completed_at=clock_timestamp(),updated_by=actor,updated_at=clock_timestamp()
    where id=p_task_id and circle_id=p_circle_id and completed_at is null;
  if not found then raise exception 'This task is missing or already complete. Refresh your care data.'; end if;
end;
$$;

create or replace function public.send_care_handover(p_circle_id uuid, p_recipient_id uuid, p_note text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id); result uuid;
begin
  perform 1 from public.care_circles where id = p_circle_id for update;
  if not exists(select 1 from public.profiles where id=actor and role='caregiver') or actor=p_recipient_id
     or not exists(select 1 from public.memberships m join public.profiles p on p.id=m.user_id
       where m.circle_id=p_circle_id and m.user_id=p_recipient_id and p.role='caregiver') then
    raise exception 'A caregiver must choose a different caregiver in this care circle.' using errcode='42501';
  end if;
  insert into public.handovers(circle_id,sender_id,recipient_id,note)
    values(p_circle_id,actor,p_recipient_id,btrim(p_note)) returning id into result;
  insert into public.handover_task_snapshots(handover_id,circle_id,task_id,title,instructions,scheduled_at,assigned_to)
    select result,circle_id,id,title,instructions,scheduled_at,assigned_to from public.tasks
    where circle_id=p_circle_id and completed_at is null;
  return result;
end;
$$;

create or replace function public.delete_care_task(p_circle_id uuid, p_task_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id);
begin
  -- Use the same lock/order as completion, editing, and snapshot creation.
  -- A competing completion either wins first (deletion fails) or finds the
  -- task already deleted. Never delete a completed row or rewrite history.
  perform 1 from public.care_circles where id = p_circle_id for update;
  -- Hold membership until commit so removal cannot interleave authorization.
  perform 1 from public.memberships where circle_id = p_circle_id and user_id = actor
    for key share;
  if not found then
    raise exception 'You do not have access to this care circle.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.care_circles where id = p_circle_id and patient_id = actor)
     and not exists (select 1 from public.profiles where id = actor and role = 'caregiver') then
    raise exception 'Only this circle''s patient owner or caregiver members can delete tasks.' using errcode = '42501';
  end if;
  delete from public.tasks where id = p_task_id and circle_id = p_circle_id and completed_at is null;
  if not found then
    raise exception 'This task is missing or already complete. Refresh your care data.';
  end if;
  -- The existing tasks_signal DELETE trigger invalidates every member's view.
end;
$$;

create or replace function public.cancel_care_handover(p_circle_id uuid, p_handover_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id);
begin
  -- Hold membership until commit, including if an administrator removes it.
  perform 1 from public.memberships where circle_id = p_circle_id and user_id = actor for key share;
  if not found then
    raise exception 'You do not have access to this care circle.' using errcode = '42501';
  end if;
  if p_reason is null or length(btrim(p_reason)) not between 1 and 2000
     or p_reason !~ '[^[:space:]]' then
    raise exception 'Enter a cancellation reason (1-2000 characters).';
  end if;
  -- Both actions update the same row only while awaiting. Concurrent UPDATEs
  -- lock the row and recheck these predicates after the winner commits.
  update public.handovers set canceled_by = actor, canceled_at = clock_timestamp(), cancellation_reason = btrim(p_reason)
    where id = p_handover_id and circle_id = p_circle_id and sender_id = actor
      and acknowledged_at is null and canceled_at is null;
  if not found then
    raise exception 'Only the sender can cancel an awaiting handover. It may already be acknowledged or canceled.' using errcode = '42501';
  end if;
  -- Existing handovers_signal UPDATE trigger refreshes all current members.
end;
$$;

create or replace function public.acknowledge_care_handover(p_circle_id uuid, p_handover_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.lock_circle_member(p_circle_id);
begin
  perform 1 from public.memberships where circle_id = p_circle_id and user_id = actor for key share;
  if not found then
    raise exception 'You do not have access to this care circle.' using errcode = '42501';
  end if;
  update public.handovers set acknowledged_by = actor, acknowledged_at = clock_timestamp()
    where id = p_handover_id and circle_id = p_circle_id and recipient_id = actor
      and acknowledged_at is null and canceled_at is null;
  if not found then
    if exists (select 1 from public.handovers where id = p_handover_id and circle_id = p_circle_id and canceled_at is not null) then
      raise exception 'This handover was canceled and cannot be acknowledged.';
    end if;
    raise exception 'Only the recipient can acknowledge an unacknowledged handover.' using errcode = '42501';
  end if;
end;
$$;

create or replace function public.redeem_circle_invite(p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := auth.uid(); invitation public.circle_invites;
begin
  if not exists(select 1 from public.profiles where id = actor and role = 'caregiver') then
    raise exception 'Sign in with a caregiver account to join a circle.' using errcode = '42501';
  end if;
  if p_code is null or btrim(p_code) !~ '^[a-fA-F0-9]{32}$' then
    raise exception 'Invite code is invalid, expired, or already used.';
  end if;
  select * into invitation from public.circle_invites
    where code_hash = encode(extensions.digest(lower(btrim(p_code)),'sha256'),'hex') for update;
  if not found or invitation.redeemed_at is not null or invitation.expires_at <= clock_timestamp() then
    raise exception 'Invite code is invalid, expired, or already used.';
  end if;
  -- Serialize rejoining with owner removal. A new valid invite can restore membership.
  perform 1 from public.care_circles where id = invitation.circle_id for update;
  if exists(select 1 from public.memberships where circle_id = invitation.circle_id and user_id = actor) then
    raise exception 'You already belong to this care circle. This code has not been used.';
  end if;
  insert into public.memberships(circle_id,user_id) values(invitation.circle_id,actor);
  update public.circle_invites set redeemed_by = actor, redeemed_at = clock_timestamp() where id = invitation.id;
  return invitation.circle_id;
end;
$$;
-- CREATE OR REPLACE retains existing authenticated-only RPC grants.
