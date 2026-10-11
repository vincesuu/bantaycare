-- Additive upgrade: preserve every original note, snapshot and acknowledgment.
alter table public.handovers
  add column canceled_by uuid references public.profiles(id),
  add column canceled_at timestamptz,
  add column cancellation_reason text,
  add constraint handover_cancellation_valid check (
    (canceled_by is null and canceled_at is null and cancellation_reason is null)
    or (canceled_by is not null and canceled_at is not null
        and cancellation_reason is not null
        and length(btrim(cancellation_reason)) between 1 and 2000
        and cancellation_reason ~ '[^[:space:]]'
        and canceled_by = sender_id and acknowledged_at is null)
  );

create or replace function private.guard_handover() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' then raise exception 'Handover history cannot be deleted.'; end if;
  if (to_jsonb(new) - 'acknowledged_by' - 'acknowledged_at' - 'canceled_by' - 'canceled_at' - 'cancellation_reason')
     is distinct from
     (to_jsonb(old) - 'acknowledged_by' - 'acknowledged_at' - 'canceled_by' - 'canceled_at' - 'cancellation_reason') then
    raise exception 'Handover contents are immutable.';
  end if;
  if old.acknowledged_at is not null or old.canceled_at is not null then
    raise exception 'A resolved handover cannot be changed again.';
  end if;
  if new.canceled_by is not null or new.canceled_at is not null or new.cancellation_reason is not null then
    if new.canceled_by is distinct from auth.uid()
       or new.canceled_by is distinct from old.sender_id
       or new.canceled_at is null or new.cancellation_reason is null
       or length(btrim(new.cancellation_reason)) not between 1 and 2000
       or new.cancellation_reason !~ '[^[:space:]]'
       or new.acknowledged_by is not null or new.acknowledged_at is not null
       or not private.member_of(old.circle_id) then
      raise exception 'Only the member sender can cancel an awaiting handover with a reason.';
    end if;
  elsif new.acknowledged_by is distinct from auth.uid()
     or new.acknowledged_by is distinct from old.recipient_id
     or new.acknowledged_at is null or not private.member_of(old.circle_id) then
    raise exception 'Only the recipient can acknowledge once.';
  end if;
  return new;
end;
$$;

create function public.cancel_care_handover(p_circle_id uuid, p_handover_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.require_member(p_circle_id);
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
declare actor uuid := private.require_member(p_circle_id);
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
revoke all on function private.guard_handover() from public, anon, authenticated;
revoke all on function public.cancel_care_handover(uuid,uuid,text), public.acknowledge_care_handover(uuid,uuid)
  from public, anon, authenticated;
grant execute on function public.cancel_care_handover(uuid,uuid,text), public.acknowledge_care_handover(uuid,uuid)
  to authenticated;
-- read_care_circle already serializes the entire row; no read/RLS/publication
-- changes or client table write grants are needed.
