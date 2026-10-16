begin;
create extension if not exists pgtap with schema extensions;
set local search_path=public,extensions;
select no_plan();
-- Fictional local fixtures only. Auth admin API is tested separately with fakes.
insert into auth.users(id,raw_user_meta_data) values
 ('a1000000-0000-0000-0000-000000000001','{"display_name":"Patient one","role":"patient"}'),
 ('a1000000-0000-0000-0000-000000000002','{"display_name":"Patient two","role":"patient"}'),
 ('a1000000-0000-0000-0000-000000000003','{"display_name":"Original caregiver","role":"caregiver"}'),
 ('a1000000-0000-0000-0000-000000000004','{"display_name":"Remaining caregiver","role":"caregiver"}'),
 ('a1000000-0000-0000-0000-000000000005','{"display_name":"Outsider","role":"caregiver"}');
insert into public.care_circles(id,patient_id) values
 ('a2000000-0000-0000-0000-000000000001','a1000000-0000-0000-0000-000000000001'),
 ('a2000000-0000-0000-0000-000000000002','a1000000-0000-0000-0000-000000000002');
insert into public.memberships(circle_id,user_id)
select c.id,p.id from public.care_circles c cross join public.profiles p
where c.id::text like 'a200%' and (p.id=c.patient_id or p.id in
 ('a1000000-0000-0000-0000-000000000003','a1000000-0000-0000-0000-000000000004'));
create temp table deletion_ids(key text primary key,value text);
grant all on deletion_ids to authenticated;
select set_config('request.jwt.claim.sub','a1000000-0000-0000-0000-000000000003',true);
insert into deletion_ids values
 ('completed',public.save_care_task('a2000000-0000-0000-0000-000000000001',null,'Original caregiver care','Original caregiver instructions',clock_timestamp(),'a1000000-0000-0000-0000-000000000003')::text),
 ('pending',public.save_care_task('a2000000-0000-0000-0000-000000000001',null,'Pending','','2035-01-01','a1000000-0000-0000-0000-000000000003')::text),
 ('other-completed',public.save_care_task('a2000000-0000-0000-0000-000000000002',null,'Other care','Retained instructions',clock_timestamp(),'a1000000-0000-0000-0000-000000000003')::text),
 ('handover',public.send_care_handover('a2000000-0000-0000-0000-000000000001','a1000000-0000-0000-0000-000000000004','Original caregiver appears in free text')::text),
 ('other-handover',public.send_care_handover('a2000000-0000-0000-0000-000000000002','a1000000-0000-0000-0000-000000000004','Other original caregiver note')::text),
 ('recurrence',public.create_recurring_care_task('a2000000-0000-0000-0000-000000000001','Repeating','','daily','{}',current_date,'09:00','UTC',null,'a1000000-0000-0000-0000-000000000003')::text);
select public.complete_care_task('a2000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='completed'));
select public.complete_care_task('a2000000-0000-0000-0000-000000000002',(select value::uuid from deletion_ids where key='other-completed'));
insert into deletion_ids select 'completed-json',to_jsonb(t)::text from public.tasks t where id=(select value::uuid from deletion_ids where key='completed');
insert into deletion_ids select 'snapshots-json',jsonb_agg(to_jsonb(s) order by handover_id,task_id)::text from public.handover_task_snapshots s where circle_id::text like 'a200%';
set local role authenticated;
select throws_ok($$select public.request_account_deletion(auth.uid())$$,'42501',null,'normal JWT cannot bypass password-verifying endpoint');
select throws_ok($$select public.list_due_account_deletions()$$,'42501',null,'normal user cannot list deletion jobs');
select throws_ok($$select public.prepare_account_finalization(auth.uid(),gen_random_uuid())$$,'42501',null,'normal user cannot invoke cleanup');
select throws_ok($$select public.complete_account_finalization(auth.uid(),gen_random_uuid())$$,'42501',null,'normal user cannot fabricate completion');
select throws_ok($$insert into private.account_cleanup_context values(txid_current(),pg_backend_pid(),'a2000000-0000-0000-0000-000000000001')$$,'42501',null,'normal user cannot forge cleanup capability');
reset role;
select public.request_account_deletion('a1000000-0000-0000-0000-000000000001');
insert into deletion_ids select 'patient-first',request_id::text from public.account_deletions where user_id='a1000000-0000-0000-0000-000000000001';
select is((select delete_after-requested_at from public.account_deletions where user_id='a1000000-0000-0000-0000-000000000001'),interval '168 hours','deadline is exactly seven elapsed days');
select public.request_account_deletion('a1000000-0000-0000-0000-000000000001');
select is((select request_id::text from public.account_deletions where user_id='a1000000-0000-0000-0000-000000000001'),(select value from deletion_ids where key='patient-first'),'duplicate request does not extend period/change request ID');
select is((select count(*)::int from public.memberships where circle_id='a2000000-0000-0000-0000-000000000001'),3,'patient suspension preserves memberships');
select ok((select bool_and(not is_member) from public.care_circle_updates where circle_id='a2000000-0000-0000-0000-000000000001'),'suspension emits caregiver revocation signals');
select is(private.generate_care_occurrences('a2000000-0000-0000-0000-000000000001',clock_timestamp()+interval '40 days'),0,'Cron generation skips suspended circle');
select set_config('request.jwt.claim.sub','a1000000-0000-0000-0000-000000000001',true);
set local role authenticated;
select is(public.get_account_deletion_status()->>'status','pending','pending patient can read own deletion status');
select is((select count(*)::int from public.profiles),0,'pending patient cannot read profiles');
select is((select count(*)::int from public.tasks),0,'pending patient RLS hides care');
select is((select count(*)::int from public.care_circle_updates),0,'pending patient cannot enumerate circle signals');
select ok((select restricted from public.account_status_updates where user_id=auth.uid()),'pending patient can see own minimal account signal');
select throws_ok($$select public.sync_care_circle('a2000000-0000-0000-0000-000000000001')$$,'42501',null,'pending patient cannot sync');
select throws_ok($$select public.create_care_circle('Bypass')$$,'42501',null,'pending patient cannot create another circle');
select throws_ok($$select public.create_circle_invite('a2000000-0000-0000-0000-000000000001')$$,'42501',null,'pending patient cannot issue invitations');
select set_config('request.jwt.claim.sub','a1000000-0000-0000-0000-000000000003',true);
select throws_ok($$select public.read_care_circle('a2000000-0000-0000-0000-000000000001')$$,'42501',null,'caregiver cannot read suspended circle');
select throws_ok($$select public.complete_care_task('a2000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='pending'))$$,'42501',null,'caregiver cannot write suspended circle');
select lives_ok($$select public.sync_care_circle('a2000000-0000-0000-0000-000000000002')$$,'other patient circle remains accessible');
select set_config('request.jwt.claim.sub','a1000000-0000-0000-0000-000000000001',true);
select is(public.cancel_account_deletion()->>'status','canceled','patient cancellation confirmed online');
select throws_ok($$select public.cancel_account_deletion()$$,'42501',null,'cancellation cannot run twice');
select set_config('request.jwt.claim.sub','a1000000-0000-0000-0000-000000000003',true);
select lives_ok($$select public.sync_care_circle('a2000000-0000-0000-0000-000000000001')$$,'existing caregiver access restored after patient cancellation');
reset role;
select is(public.prepare_account_finalization('a1000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='patient-first'))->>'ready','false','cancellation wins: worker cannot finalize old request');
select public.request_account_deletion('a1000000-0000-0000-0000-000000000003');
insert into deletion_ids select 'caregiver-first',request_id::text from public.account_deletions where user_id='a1000000-0000-0000-0000-000000000003';
select is((select count(*)::int from public.memberships where user_id='a1000000-0000-0000-0000-000000000003'),0,'caregiver request removes every membership');
select ok((select assigned_to is null from public.tasks where id=(select value::uuid from deletion_ids where key='pending')),'pending task unassigned immediately');
select ok((select assigned_to is null from public.task_recurrences where id=(select value::uuid from deletion_ids where key='recurrence')),'recurring assignment cleared immediately');
select is((select to_jsonb(t) from public.tasks t where id=(select value::uuid from deletion_ids where key='completed')),(select value::jsonb from deletion_ids where key='completed-json'),'completed attribution unchanged during grace');
select is((select jsonb_agg(to_jsonb(s) order by handover_id,task_id) from public.handover_task_snapshots s where circle_id::text like 'a200%'),(select value::jsonb from deletion_ids where key='snapshots-json'),'original snapshots unchanged during grace');
select is((select display_name from public.circle_identities where circle_id='a2000000-0000-0000-0000-000000000001' and user_id='a1000000-0000-0000-0000-000000000003'),'Original caregiver','historical display identity retained during grace');
select set_config('request.jwt.claim.sub','a1000000-0000-0000-0000-000000000003',true);
set local role authenticated;
select throws_ok($$select public.save_care_task('a2000000-0000-0000-0000-000000000002',null,'Bypass','','2035-01-01','a1000000-0000-0000-0000-000000000004')$$,'42501',null,'pending caregiver cannot write another formerly joined circle');
select throws_ok($$select public.redeem_circle_invite('00000000000000000000000000000000')$$,'42501',null,'pending caregiver cannot redeem invites');
select is(public.cancel_account_deletion()->>'status','canceled','caregiver can cancel before deadline');
select is((select count(*)::int from public.memberships where user_id=auth.uid()),0,'caregiver cancellation never restores memberships');
select throws_ok($$select public.read_care_circle('a2000000-0000-0000-0000-000000000001')$$,'42501',null,'canceled caregiver still needs invitation');
reset role;
-- Explicit administrator fixture rejoins; cancellation itself did not do it.
insert into public.memberships(circle_id,user_id) values
 ('a2000000-0000-0000-0000-000000000001','a1000000-0000-0000-0000-000000000003'),
 ('a2000000-0000-0000-0000-000000000002','a1000000-0000-0000-0000-000000000003');
select public.request_account_deletion('a1000000-0000-0000-0000-000000000003');
insert into deletion_ids select 'caregiver-final',request_id::text from public.account_deletions where user_id='a1000000-0000-0000-0000-000000000003';
select isnt((select value from deletion_ids where key='caregiver-final'),(select value from deletion_ids where key='caregiver-first'),'new request gets a fresh ID after cancellation');
select is(public.prepare_account_finalization('a1000000-0000-0000-0000-000000000003',(select value::uuid from deletion_ids where key='caregiver-final'))->>'ready','false','worker cannot finalize before deadline');
update public.account_deletions set requested_at=now()-interval '192 hours',delete_after=now()-interval '24 hours' where user_id='a1000000-0000-0000-0000-000000000003';
-- Use one statement timestamp, preserving the exact interval check.
update public.account_deletions set delete_after=requested_at+interval '168 hours' where user_id='a1000000-0000-0000-0000-000000000003';
set local role authenticated;
select is(public.get_account_deletion_status()->>'can_cancel','false','server disables cancellation after deadline');
select throws_ok($$select public.cancel_account_deletion()$$,'42501',null,'deadline enforced even before worker starts');
reset role;
select is(public.prepare_account_finalization('a1000000-0000-0000-0000-000000000003',(select value::uuid from deletion_ids where key='caregiver-first'))->>'ready','false','stale worker cannot finalize a replacement request');
select is(public.prepare_account_finalization('a1000000-0000-0000-0000-000000000003',(select value::uuid from deletion_ids where key='caregiver-final'))->>'ready','true','caregiver database cleanup prepared');
set local role authenticated;
select throws_ok($$select public.cancel_account_deletion()$$,'42501',null,'finalization wins: cancellation cannot restore the account');
reset role;
select ok((select bool_and(display_name='Deleted caregiver') from public.circle_identities where user_id='a1000000-0000-0000-0000-000000000003'),'retained structured identities anonymized in all circles');
select is((select note from public.handovers where id=(select value::uuid from deletion_ids where key='handover')),'Original caregiver appears in free text','free-text notes are retained, not falsely anonymized');
select is((select to_jsonb(t) from public.tasks t where id=(select value::uuid from deletion_ids where key='completed')),(select value::jsonb from deletion_ids where key='completed-json'),'completed record remains exact after structured anonymization');
select is(public.complete_account_finalization('a1000000-0000-0000-0000-000000000003',(select value::uuid from deletion_ids where key='caregiver-final')),false,'database cleanup alone never reports completion while Auth exists');
select public.record_account_deletion_failure('a1000000-0000-0000-0000-000000000003',(select value::uuid from deletion_ids where key='caregiver-final'),'auth_cleanup_failed');
select is((select status from public.account_deletions where user_id='a1000000-0000-0000-0000-000000000003'),'finalizing','Auth failure retains finalizing state');
select is(public.prepare_account_finalization('a1000000-0000-0000-0000-000000000003',(select value::uuid from deletion_ids where key='caregiver-final'))->>'ready','true','partial cleanup retries idempotently');
delete from auth.users where id='a1000000-0000-0000-0000-000000000003';
select is(public.complete_account_finalization('a1000000-0000-0000-0000-000000000003',(select value::uuid from deletion_ids where key='caregiver-final')),true,'completion requires confirmed Auth removal');
select is(public.complete_account_finalization('a1000000-0000-0000-0000-000000000003',(select value::uuid from deletion_ids where key='caregiver-final')),true,'duplicate finalizer completion is safe');
select ok((select auth_user_id is null and display_name='Deleted caregiver' from public.profiles where id='a1000000-0000-0000-0000-000000000003'),'history tombstone has no live Auth link');
set local role authenticated;
select throws_ok($$select public.sync_care_circle('a2000000-0000-0000-0000-000000000002')$$,'42501',null,'old JWT cannot restore care after Auth deletion');
reset role;
select public.request_account_deletion('a1000000-0000-0000-0000-000000000001');
insert into deletion_ids select 'patient-final',request_id::text from public.account_deletions where user_id='a1000000-0000-0000-0000-000000000001';
update public.account_deletions set requested_at=now()-interval '192 hours',delete_after=now()-interval '24 hours' where user_id='a1000000-0000-0000-0000-000000000001';
create function pg_temp.fail_patient_cleanup() returns trigger language plpgsql as $$
begin raise exception 'Injected database cleanup failure'; end $$;
create trigger zz_patient_cleanup_failure before delete on public.tasks
for each row execute function pg_temp.fail_patient_cleanup();
select throws_ok($$select public.prepare_account_finalization('a1000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='patient-final'))$$,'P0001','Injected database cleanup failure','failed database phase rolls back for retry');
select ok(exists(select 1 from public.care_circles where id='a2000000-0000-0000-0000-000000000001'),'database failure preserves circle data');
select is((select status from public.account_deletions where user_id='a1000000-0000-0000-0000-000000000001'),'pending','failed database transaction does not claim finalizing/completed success');
select is((select count(*)::int from private.account_cleanup_context),0,'failed transaction leaves no cleanup capability');
select public.record_account_deletion_failure('a1000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='patient-final'),'database_cleanup_failed');
drop trigger zz_patient_cleanup_failure on public.tasks;
select is(public.prepare_account_finalization('a1000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='patient-final'))->>'ready','true','patient cleanup retry bypasses guards only in authorized scope');
select is((select count(*)::int from public.care_circles where id='a2000000-0000-0000-0000-000000000001'),0,'owned circle removed');
select is((select count(*)::int from public.tasks where circle_id='a2000000-0000-0000-0000-000000000001'),0,'all owned tasks including completed removed');
select is((select count(*)::int from public.handovers where circle_id='a2000000-0000-0000-0000-000000000001'),0,'owned handovers removed');
select is((select count(*)::int from public.handover_task_snapshots where circle_id='a2000000-0000-0000-0000-000000000001'),0,'owned snapshots removed');
select is((select count(*)::int from public.task_recurrences where circle_id='a2000000-0000-0000-0000-000000000001'),0,'owned recurrence rules removed');
select is((select count(*)::int from public.task_occurrences where circle_id='a2000000-0000-0000-0000-000000000001'),0,'owned occurrence ledger removed');
select is((select count(*)::int from public.profiles where id='a1000000-0000-0000-0000-000000000001'),0,'patient profile removed');
select is((select count(*)::int from private.account_cleanup_context),0,'privileged cleanup leaves no reusable capability');
select ok(exists(select 1 from public.tasks where id=(select value::uuid from deletion_ids where key='other-completed')),'other patient circle data preserved');
select throws_ok($$delete from public.tasks where id=(select value::uuid from deletion_ids where key='other-completed')$$,'P0001','Completed tasks cannot be deleted.','completed-task protection still enforced outside finalization');
select throws_ok($$delete from public.handover_task_snapshots where handover_id=(select value::uuid from deletion_ids where key='other-handover')$$,'P0001','Task snapshots are immutable.','snapshot guard remains enforced outside cleanup');
delete from auth.users where id='a1000000-0000-0000-0000-000000000001';
select is(public.complete_account_finalization('a1000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='patient-final')),true,'patient completion confirmed only after Auth cleanup');
select is(jsonb_array_length(public.list_due_account_deletions()),0,'completed/canceled requests leave retry queue');
set local role anon;
select throws_ok($$select public.get_account_deletion_status()$$,'42501',null,'anonymous status access denied');
select throws_ok($$select public.cancel_account_deletion()$$,'42501',null,'anonymous cancellation denied');
reset role;
select * from finish();
rollback;
