-- All mutations use the verified JWT actor; clients cannot supply action identities/times.
create function private.require_member(target uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null or not private.member_of(target) then
    raise exception 'You do not have access to this care circle.' using errcode = '42501';
  end if;
  return auth.uid();
end;
$$;

create function public.create_care_circle(p_about text default '') returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := auth.uid(); result uuid;
begin
  if not exists(select 1 from public.profiles where id = actor and role = 'patient') then
    raise exception 'Only a patient account can create its own care circle.' using errcode = '42501';
  end if;
  insert into public.care_circles(patient_id, about) values(actor, btrim(p_about)) returning id into result;
  insert into public.memberships(circle_id,user_id) values(result,actor);
  return result;
end;
$$;

create function public.create_circle_invite(p_circle_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.require_member(p_circle_id); code text; expiry timestamptz := now() + interval '24 hours';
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

create function public.redeem_circle_invite(p_code text) returns uuid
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
  if exists(select 1 from public.memberships where circle_id = invitation.circle_id and user_id = actor) then
    raise exception 'You already belong to this care circle. This code has not been used.';
  end if;
  insert into public.memberships(circle_id,user_id) values(invitation.circle_id,actor);
  update public.circle_invites set redeemed_by = actor, redeemed_at = clock_timestamp() where id = invitation.id;
  return invitation.circle_id;
end;
$$;

create function public.save_care_task(p_circle_id uuid, p_task_id uuid, p_title text,
  p_instructions text, p_scheduled_at timestamptz, p_assigned_to uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.require_member(p_circle_id); result uuid;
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

create function public.complete_care_task(p_circle_id uuid, p_task_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.require_member(p_circle_id);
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

create function public.send_care_handover(p_circle_id uuid, p_recipient_id uuid, p_note text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.require_member(p_circle_id); result uuid;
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

create function public.acknowledge_care_handover(p_circle_id uuid, p_handover_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare actor uuid := private.require_member(p_circle_id);
begin
  update public.handovers set acknowledged_by=actor,acknowledged_at=clock_timestamp()
    where id=p_handover_id and circle_id=p_circle_id and recipient_id=actor and acknowledged_at is null;
  if not found then raise exception 'Only the recipient can acknowledge an unacknowledged handover.' using errcode='42501'; end if;
end;
$$;

-- A single statement provides a consistent view and checks membership even for empty circles.
create function public.read_care_circle(p_circle_id uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_member(p_circle_id);
  return (select jsonb_build_object(
    'circle', to_jsonb(c),
    'members', (select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at,p.id),'[]') from public.memberships m join public.profiles p on p.id=m.user_id where m.circle_id=c.id),
    'tasks', (select coalesce(jsonb_agg(to_jsonb(t) order by t.scheduled_at,t.id),'[]') from public.tasks t where t.circle_id=c.id),
    'handovers', (select coalesce(jsonb_agg(to_jsonb(h) order by h.sent_at desc,h.id),'[]') from public.handovers h where h.circle_id=c.id),
    'snapshots', (select coalesce(jsonb_agg(to_jsonb(s) order by s.scheduled_at,s.task_id),'[]') from public.handover_task_snapshots s where s.circle_id=c.id)
  ) from public.care_circles c where c.id=p_circle_id);
end;
$$;

revoke all on function private.require_member(uuid) from public, anon, authenticated;
revoke all on function public.create_care_circle(text), public.create_circle_invite(uuid),
  public.redeem_circle_invite(text), public.save_care_task(uuid,uuid,text,text,timestamptz,uuid),
  public.complete_care_task(uuid,uuid), public.send_care_handover(uuid,uuid,text),
  public.acknowledge_care_handover(uuid,uuid), public.read_care_circle(uuid) from public,anon,authenticated;
grant execute on function public.create_care_circle(text), public.create_circle_invite(uuid),
  public.redeem_circle_invite(text), public.save_care_task(uuid,uuid,text,text,timestamptz,uuid),
  public.complete_care_task(uuid,uuid), public.send_care_handover(uuid,uuid,text),
  public.acknowledge_care_handover(uuid,uuid), public.read_care_circle(uuid) to authenticated;
