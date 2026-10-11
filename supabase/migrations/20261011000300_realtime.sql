-- Publish only minimal, per-user invalidation signals. Care records continue to
-- be read through read_care_circle with current membership checks. In particular,
-- do not depend on DELETE event filtering/RLS to notify a removed member.
do $$
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime'
              and (not pubinsert or not pubupdate)) then
    raise exception 'supabase_realtime must publish INSERT and UPDATE. Review its existing options before applying this migration.';
  end if;
end;
$$;

create table public.care_circle_updates (
  circle_id uuid not null references public.care_circles(id),
  user_id uuid not null references public.profiles(id),
  revision bigint not null default 1,
  is_member boolean not null default true,
  primary key (circle_id, user_id)
);
alter table public.care_circle_updates enable row level security;
revoke all on public.care_circle_updates from public, anon, authenticated;
grant select on public.care_circle_updates to authenticated;
create policy own_circle_updates on public.care_circle_updates
for select to authenticated using (
  user_id = (select auth.uid())
  and (not is_member or private.member_of(circle_id))
);
-- A removed user can see only their own is_member=false tombstone (no care
-- contents). It is not updated by subsequent changes to that circle.

create function private.bump_circle_updates(target uuid) returns void
language sql security definer set search_path = '' as $$
  insert into public.care_circle_updates as signals(circle_id, user_id, revision, is_member)
    select circle_id, user_id, 1, true from public.memberships where circle_id = target
    order by user_id -- Keep concurrent writers' signal-row lock order consistent.
  on conflict (circle_id, user_id) do update
    set revision = signals.revision + 1, is_member = true;
$$;

create function private.signal_circle_change() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    perform private.bump_circle_updates(old.circle_id);
  else
    perform private.bump_circle_updates(new.circle_id);
    if tg_op = 'UPDATE' and old.circle_id is distinct from new.circle_id then
      perform private.bump_circle_updates(old.circle_id);
    end if;
  end if;
  if tg_table_name = 'memberships' and tg_op in ('DELETE', 'UPDATE') then
    if not exists (select 1 from public.memberships
                   where circle_id = old.circle_id and user_id = old.user_id) then
      insert into public.care_circle_updates as signals(circle_id, user_id, revision, is_member)
        values (old.circle_id, old.user_id, 1, false)
      on conflict (circle_id, user_id) do update
        set revision = signals.revision + 1, is_member = false;
    end if;
  end if;
  return null;
end;
$$;
revoke all on function private.bump_circle_updates(uuid), private.signal_circle_change()
  from public, anon, authenticated;

create trigger tasks_signal after insert or update or delete on public.tasks
for each row execute function private.signal_circle_change();
create trigger handovers_signal after insert or update or delete on public.handovers
for each row execute function private.signal_circle_change();
create trigger memberships_signal after insert or update or delete on public.memberships
for each row execute function private.signal_circle_change();

-- Backfill signals, never tasks or other care data, for existing memberships.
insert into public.care_circle_updates(circle_id, user_id)
select circle_id, user_id from public.memberships;

-- Preserve an existing publication and all its tables/options. Do not drop or
-- recreate it, disable RLS, or publish profiles/invites/care contents here.
do $$
begin
  if not exists (select 1 from pg_publication_tables
                 where pubname = 'supabase_realtime' and schemaname = 'public'
                   and tablename = 'care_circle_updates') then
    alter publication supabase_realtime add table public.care_circle_updates;
  end if;
end;
$$;
