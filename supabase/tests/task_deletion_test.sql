begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();

-- Fictional accounts, rolled back. Exercise actual RLS/grants and RPC bodies.
insert into auth.users(id,email,raw_user_meta_data) values
 ('40000000-0000-0000-0000-000000000001','owner@example.test','{"display_name":"Owner","role":"patient"}'),
 ('40000000-0000-0000-0000-000000000002','otherpatient@example.test','{"display_name":"Other patient","role":"patient"}'),
 ('40000000-0000-0000-0000-000000000003','sender@example.test','{"display_name":"Sender","role":"caregiver"}'),
 ('40000000-0000-0000-0000-000000000004','recipient@example.test','{"display_name":"Recipient","role":"caregiver"}'),
 ('40000000-0000-0000-0000-000000000005','outsider@example.test','{"display_name":"Outsider","role":"caregiver"}');
insert into public.care_circles(id,patient_id,about) values
 ('41000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','Deletion tests'),
 ('41000000-0000-0000-0000-000000000002','40000000-0000-0000-0000-000000000002','Separate circle');
insert into public.memberships(circle_id,user_id) values
 ('41000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001'),
 ('41000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000003'),
 ('41000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000004'),
 ('41000000-0000-0000-0000-000000000002','40000000-0000-0000-0000-000000000002'),
 ('41000000-0000-0000-0000-000000000002','40000000-0000-0000-0000-000000000003');
create temp table deletion_ids(key text primary key, value text);
grant all on deletion_ids to authenticated;
select set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000003',true);
set local role authenticated;
insert into deletion_ids values('cross-circle-task',public.save_care_task('41000000-0000-0000-0000-000000000002',null,
 'Separate circle task','',now(),'40000000-0000-0000-0000-000000000003')::text);
insert into deletion_ids values('task',public.save_care_task('41000000-0000-0000-0000-000000000001',null,
 'Original pending task','Keep these instructions','2030-01-02 09:00+08','40000000-0000-0000-0000-000000000004')::text);
insert into deletion_ids values('completed',public.save_care_task('41000000-0000-0000-0000-000000000001',null,
 'Completion wins','',now(),'40000000-0000-0000-0000-000000000004')::text);
insert into deletion_ids values('owner-task',public.save_care_task('41000000-0000-0000-0000-000000000001',null,
 'Owner deletes','',now(),'40000000-0000-0000-0000-000000000004')::text);
insert into deletion_ids values('handover',public.send_care_handover('41000000-0000-0000-0000-000000000001',
 '40000000-0000-0000-0000-000000000004','Immutable handover')::text);
select public.complete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='completed'));
select set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000004',true);
select public.acknowledge_care_handover('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='handover'));
insert into deletion_ids select 'snapshots',jsonb_agg(to_jsonb(s) order by task_id)::text from public.handover_task_snapshots s;
insert into deletion_ids select 'handovers',jsonb_agg(to_jsonb(h))::text from public.handovers h;
insert into deletion_ids select 'completion',to_jsonb(t)::text from public.tasks t where id=(select value::uuid from deletion_ids where key='completed');
insert into deletion_ids select 'revisions',jsonb_object_agg(user_id,revision)::text from public.care_circle_updates where circle_id='41000000-0000-0000-0000-000000000001';
-- SELECT RLS exposes only the current recipient's signal; compare all later as admin.
reset role;
update deletion_ids set value=(select jsonb_object_agg(user_id,revision)::text from public.care_circle_updates where circle_id='41000000-0000-0000-0000-000000000001') where key='revisions';

select set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000005',true);
set local role authenticated;
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='task'))$$,
 '42501','You do not have access to this care circle.','uninvited caregiver cannot delete a known task ID');
select set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000002',true);
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='task'))$$,
 '42501','You do not have access to this care circle.','another patient role grants no access');
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000002',(select value::uuid from deletion_ids where key='task'))$$,
 'P0001','This task is missing or already complete. Refresh your care data.','authorized circle cannot delete another circle task');
reset role;
-- Even an administratively added patient member is not the owner/caregiver.
insert into public.memberships values('41000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000002',now());
set local role authenticated;
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='task'))$$,
 '42501','Only this circle''s patient owner or caregiver members can delete tasks.','nonowner patient member cannot delete');
reset role;
delete from public.memberships where circle_id='41000000-0000-0000-0000-000000000001' and user_id='40000000-0000-0000-0000-000000000002';

select set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000003',true);
set local role authenticated;
select throws_ok($$delete from public.tasks where id=(select value::uuid from deletion_ids where key='task')$$,'42501',null,'direct task DELETE cannot bypass RPC');
select throws_ok($$delete from public.handover_task_snapshots$$,'42501',null,'clients cannot delete snapshot history');
select lives_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='task'))$$,
 'caregiver member can delete a task assigned to another caregiver');
select is((select count(*)::int from public.tasks where id=(select value::uuid from deletion_ids where key='task')),0,'live task removed');
select is((select jsonb_agg(to_jsonb(s) order by task_id) from public.handover_task_snapshots s),
 (select value::jsonb from deletion_ids where key='snapshots'),'all snapshot IDs, contents, assignments and times preserved');
select is((select jsonb_agg(to_jsonb(h)) from public.handovers h),
 (select value::jsonb from deletion_ids where key='handovers'),'notes and acknowledgment identity/time unchanged');
select is(jsonb_array_length(public.read_care_circle('41000000-0000-0000-0000-000000000001')->'snapshots'),3,'restoration includes snapshot of deleted task');
select is(jsonb_array_length(public.read_care_circle('41000000-0000-0000-0000-000000000001')->'tasks'),2,'restoration excludes deleted live task');
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='task'))$$,
 'P0001','This task is missing or already complete. Refresh your care data.','duplicate delete is not false success');
select throws_ok($$select public.complete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='task'))$$,
 'P0001','This task is missing or already complete. Refresh your care data.','delete wins: competing completion fails');
select throws_ok($$select public.save_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='task'),
 'Resurrect','',now(),auth.uid())$$,'P0001','This task is missing or already complete. Refresh your care data.','stale editor cannot resurrect deleted task');
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='completed'))$$,
 'P0001','This task is missing or already complete. Refresh your care data.','completion wins: competing deletion fails');
select is((select to_jsonb(t) from public.tasks t where id=(select value::uuid from deletion_ids where key='completed')),
 (select value::jsonb from deletion_ids where key='completion'),'failed deletion preserves entire completion record');
reset role;
select ok((select bool_and(revision > ((select value::jsonb from deletion_ids where key='revisions')->>user_id::text)::bigint)
 from public.care_circle_updates where circle_id='41000000-0000-0000-0000-000000000001' and is_member),
 'existing DELETE signal refreshes patient and both caregiver sessions');
select throws_ok($$delete from public.tasks where id=(select value::uuid from deletion_ids where key='completed')$$,
 'P0001','Completed tasks cannot be deleted.','completed deletion rejected even through privileged SQL');
select throws_ok($$update public.handover_task_snapshots set title='Changed'$$,'P0001','Task snapshots are immutable.','snapshots remain immutable after deletion');
select throws_ok($$delete from public.handover_task_snapshots$$,'P0001','Task snapshots are immutable.','snapshots still cannot be deleted');
select throws_ok($$insert into public.handover_task_snapshots(handover_id,circle_id,task_id,title,instructions,scheduled_at,assigned_to)
 values((select value::uuid from deletion_ids where key='handover'),'41000000-0000-0000-0000-000000000001',gen_random_uuid(),
 'Invalid','',now(),'40000000-0000-0000-0000-000000000004')$$,'23503','A snapshot must reference a task in its care circle.','insertion still requires a live task in the same circle');
select throws_ok($$insert into public.handover_task_snapshots(handover_id,circle_id,task_id,title,instructions,scheduled_at,assigned_to)
 values((select value::uuid from deletion_ids where key='handover'),'41000000-0000-0000-0000-000000000001',
 (select value::uuid from deletion_ids where key='cross-circle-task'),'Cross-circle','',now(),'40000000-0000-0000-0000-000000000003')$$,
 '23503','A snapshot must reference a task in its care circle.','replacement guard rejects existing task from another circle');

select set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000001',true);
set local role authenticated;
select lives_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='owner-task'))$$,'patient owner can delete pending task');
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='completed'))$$,
 'P0001','This task is missing or already complete. Refresh your care data.','owner cannot delete completed task');
reset role;
insert into public.memberships values('41000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000005',now());
delete from public.memberships where circle_id='41000000-0000-0000-0000-000000000001' and user_id='40000000-0000-0000-0000-000000000005';
select set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000005',true);
set local role authenticated;
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',(select value::uuid from deletion_ids where key='completed'))$$,
 '42501','You do not have access to this care circle.','removed member cannot delete');
reset role;
select set_config('request.jwt.claim.sub','',true);
set local role anon;
select throws_ok($$select public.delete_care_task('41000000-0000-0000-0000-000000000001',gen_random_uuid())$$,'42501',null,'anonymous RPC execution denied');
reset role;
select * from finish();
rollback;
