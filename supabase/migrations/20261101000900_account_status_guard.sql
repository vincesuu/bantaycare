-- Fail closed for orphaned/deleted Auth identities with no restricted deletion
-- job. A stale JWT must not receive an active/canceled account status. Existing
-- pending/finalizing/completed jobs remain readable by their own user ID.
create or replace function public.get_account_deletion_status() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in to check deletion status.' using errcode='42501';
  end if;
  if not private.account_active(auth.uid()) and not exists (
    select 1 from public.account_deletions where user_id=auth.uid()
      and status in ('pending','finalizing','completed')
  ) then
    raise exception 'This account is unavailable. Sign out and sign in online again.' using errcode='42501';
  end if;
  return private.deletion_status(auth.uid());
end;
$$;
revoke all on function public.get_account_deletion_status() from public,anon,authenticated;
grant execute on function public.get_account_deletion_status() to authenticated;
