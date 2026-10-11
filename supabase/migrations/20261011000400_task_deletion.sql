-- A snapshot keeps the original task ID and contents after the live task is
-- deleted. Keep the handover FK and all existing immutable-history guards.
alter table public.handover_task_snapshots
  drop constraint handover_task_snapshots_task_id_circle_id_fkey;

-- Retain the old FK's insertion-time circle/task integrity without coupling
-- the lifetime of immutable history to that of a pending task.
create function private.require_snapshot_task() returns trigger
language plpgsql set search_path = '' as $$
begin
  perform 1 from public.tasks where id = new.task_id and circle_id = new.circle_id
    for key share;
  if not found then
    raise exception 'A snapshot must reference a task in its care circle.' using errcode = '23503';
  end if;
  return new;
end;
$$;
create trigger snapshot_task_exists before insert on public.handover_task_snapshots
for each row execute function private.require_snapshot_task();

create function private.guard_task_deletion() returns trigger
language plpgsql set search_path = '' as $$
begin
  if old.completed_at is not null then
    raise exception 'Completed tasks cannot be deleted.';
  end if;
  return old;
end;
$$;
create trigger completed_task_delete_guard before delete on public.tasks
for each row execute function private.guard_task_deletion();
revoke all on function private.require_snapshot_task(), private.guard_task_deletion()
  from public, anon, authenticated;

create function public.delete_care_task(p_circle_id uuid, p_task_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.require_member(p_circle_id);
begin
  -- Use the same lock/order as completion, editing, and snapshot creation.
  -- A competing completion either wins first (deletion fails) or finds the
  -- task already deleted. Never delete a completed row or rewrite history.
  perform 1 from public.care_circles where id = p_circle_id for update;
  perform private.require_member(p_circle_id);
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
revoke all on function public.delete_care_task(uuid, uuid) from public, anon, authenticated;
grant execute on function public.delete_care_task(uuid, uuid) to authenticated;
