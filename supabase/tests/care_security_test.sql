begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();

-- This fixture runs in a transaction and never persists accounts or patient data.
insert into auth.users(id,email,raw_user_meta_data) values
 ('10000000-0000-0000-0000-000000000001','patient1@example.test','{"display_name":"Patient One","role":"patient"}'),
 ('10000000-0000-0000-0000-000000000002','patient2@example.test','{"display_name":"Patient Two","role":"patient"}'),
 ('10000000-0000-0000-0000-000000000003','caregiver1@example.test','{"display_name":"Caregiver One","role":"caregiver"}'),
 ('10000000-0000-0000-0000-000000000004','caregiver2@example.test','{"display_name":"Caregiver Two","role":"caregiver"}'),
 ('10000000-0000-0000-0000-000000000005','outsider@example.test','{"display_name":"Uninvited","role":"caregiver"}');
create temp table test_ids(key text primary key,value text);
grant all on test_ids to authenticated;

select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000001',true);
set local role authenticated;
insert into test_ids values('circle1',public.create_care_circle('Patient one summary')::text);
insert into test_ids values('invite1',public.create_circle_invite((select value::uuid from test_ids where key='circle1'))::text);
insert into test_ids values('invite2',public.create_circle_invite((select value::uuid from test_ids where key='circle1'))::text);
insert into test_ids values('expired',public.create_circle_invite((select value::uuid from test_ids where key='circle1'))::text);
select is((select count(*)::int from public.memberships),1,'creator is a member');
select throws_ok($$select public.create_care_circle('duplicate')$$,'23505',null,'a patient has one own circle');
select throws_ok($$select public.redeem_circle_invite((select value::jsonb->>'code' from test_ids where key='invite1'))$$,'42501',
 'Sign in with a caregiver account to join a circle.','patients cannot redeem caregiver invites');
select throws_ok($$update public.profiles set role='caregiver'$$,'42501',null,'clients cannot change account role');
select throws_ok($$select * from public.circle_invites$$,'42501',null,'invite hashes are not readable');

reset role;
update public.circle_invites set created_at=now()-interval '2 days',expires_at=now()-interval '1 day'
 where code_hash=encode(extensions.digest((select value::jsonb->>'code' from test_ids where key='expired'),'sha256'),'hex');
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000002',true);
set local role authenticated;
insert into test_ids values('circle2',public.create_care_circle('Separate patient')::text);
select is((select count(*)::int from public.care_circles),1,'another patient sees only their circle');
select is((select count(*)::int from public.profiles),1,'same role does not expose other patient profiles');
select throws_ok($$select public.read_care_circle((select value::uuid from test_ids where key='circle1'))$$,'42501',
 'You do not have access to this care circle.','patient role grants no cross-patient access');
select throws_ok($$select public.create_circle_invite((select value::uuid from test_ids where key='circle1'))$$,'42501',
 'You do not have access to this care circle.','other patient cannot invite into a circle');

select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000003',true);
select is((select count(*)::int from public.care_circles),0,'caregiver has no implicit circle access');
select throws_ok($$select public.create_care_circle('not patient')$$,'42501',
 'Only a patient account can create its own care circle.','caregivers cannot create patient circles');
select throws_ok($$select public.redeem_circle_invite('bad-code')$$,'P0001',
 'Invite code is invalid, expired, or already used.','malformed invite rejected on server');
select throws_ok($$select public.redeem_circle_invite((select value::jsonb->>'code' from test_ids where key='expired'))$$,'P0001',
 'Invite code is invalid, expired, or already used.','server clock enforces expiry');
select is(public.redeem_circle_invite((select value::jsonb->>'code' from test_ids where key='invite1'))::text,
 (select value from test_ids where key='circle1'),'valid invite creates membership');
select throws_ok($$select public.redeem_circle_invite((select value::jsonb->>'code' from test_ids where key='invite1'))$$,'P0001',
 'Invite code is invalid, expired, or already used.','invite cannot be reused');
select is((select count(*)::int from public.care_circles),1,'redeeming reveals only the invited circle');
select throws_ok($$select public.create_circle_invite((select value::uuid from test_ids where key='circle1'))$$,'42501',
 'Only this circle''s patient can invite caregivers.','a caregiver member cannot issue invites');

select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000004',true);
select is(public.redeem_circle_invite((select value::jsonb->>'code' from test_ids where key='invite2'))::text,
 (select value from test_ids where key='circle1'),'different single-use invite admits second caregiver');
select throws_ok($$select public.redeem_circle_invite((select value::jsonb->>'code' from test_ids where key='invite1'))$$,'P0001',
 'Invite code is invalid, expired, or already used.','used invite cannot admit a different caregiver');

select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000003',true);
insert into test_ids values('task',public.save_care_task((select value::uuid from test_ids where key='circle1'),null,
 'Original task','Original instructions','2030-01-02 09:00:00+08','10000000-0000-0000-0000-000000000004')::text);
select is((select created_by from public.tasks),auth.uid(),'task creator is auth.uid');
select is((select scheduled_at from public.tasks),'2030-01-02 01:00:00+00'::timestamptz,'task instant is preserved');
select throws_ok($$insert into public.tasks(circle_id,title,scheduled_at,assigned_to,created_by,updated_by)
 values((select value::uuid from test_ids where key='circle1'),'Forged',now(),auth.uid(),auth.uid(),auth.uid())$$,
 '42501',null,'direct writes cannot bypass server rules');
select throws_ok($$select public.save_care_task((select value::uuid from test_ids where key='circle1'),null,'Cross-circle assignee','',now(),'10000000-0000-0000-0000-000000000005')$$,
 'P0001','Assign a caregiver who belongs to this care circle.','assignee must belong to circle');
select throws_ok($$select public.send_care_handover((select value::uuid from test_ids where key='circle1'),auth.uid(),'Self')$$,
 '42501','A caregiver must choose a different caregiver in this care circle.','recipient must differ from sender');
insert into test_ids values('handover',public.send_care_handover((select value::uuid from test_ids where key='circle1'),
 '10000000-0000-0000-0000-000000000004','Please review the pending care.')::text);
select is((select sender_id from public.handovers),auth.uid(),'handover sender is auth.uid');
select is((select count(*)::int from public.handover_task_snapshots),1,'snapshot captures pending tasks');
select public.save_care_task((select value::uuid from test_ids where key='circle1'),(select value::uuid from test_ids where key='task'),
 'Edited task','Edited instructions','2030-01-03 10:00:00+08','10000000-0000-0000-0000-000000000003');
select is((select title from public.handover_task_snapshots),'Original task','editing task leaves original snapshot intact');
select throws_ok($$select public.acknowledge_care_handover((select value::uuid from test_ids where key='circle1'),(select value::uuid from test_ids where key='handover'))$$,
 '42501','Only the recipient can acknowledge an unacknowledged handover.','sender cannot acknowledge');

select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000004',true);
select lives_ok($$select public.acknowledge_care_handover((select value::uuid from test_ids where key='circle1'),(select value::uuid from test_ids where key='handover'))$$,'recipient can acknowledge');
select is((select acknowledged_by from public.handovers),auth.uid(),'acknowledgment records auth.uid');
select ok((select acknowledged_at is not null from public.handovers),'acknowledgment has server time');
select ok((select completed_at is null from public.tasks),'acknowledgment does not complete tasks');
select throws_ok($$select public.acknowledge_care_handover((select value::uuid from test_ids where key='circle1'),(select value::uuid from test_ids where key='handover'))$$,
 '42501','Only the recipient can acknowledge an unacknowledged handover.','duplicate acknowledgment prevented');
select lives_ok($$select public.complete_care_task((select value::uuid from test_ids where key='circle1'),(select value::uuid from test_ids where key='task'))$$,'caregiver can complete');
select is((select completed_by from public.tasks),auth.uid(),'completion records authenticated actor, not assignee');
select ok((select completed_at is not null from public.tasks),'completion has server time');
select throws_ok($$select public.complete_care_task((select value::uuid from test_ids where key='circle1'),(select value::uuid from test_ids where key='task'))$$,
 'P0001','This task is missing or already complete. Refresh your care data.','duplicate completion prevented');
select is((select title from public.handover_task_snapshots),'Original task','completion preserves snapshot');
select is(jsonb_array_length(public.read_care_circle((select value::uuid from test_ids where key='circle1'))->'tasks'),1,'restored cloud view includes completed task');
select ok((public.read_care_circle((select value::uuid from test_ids where key='circle1'))->'handovers'->0->>'acknowledged_at') is not null,'restored view includes acknowledgment');

select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000005',true);
select is((select count(*)::int from public.tasks),0,'nonmember cannot select tasks');
select is((select count(*)::int from public.handovers),0,'nonmember cannot select handovers');
select is((select count(*)::int from public.handover_task_snapshots),0,'nonmember cannot select snapshots');
select is((select count(*)::int from public.memberships),0,'nonmember cannot enumerate circle members');
select throws_ok($$select public.complete_care_task((select value::uuid from test_ids where key='circle1'),(select value::uuid from test_ids where key='task'))$$,
 '42501','You do not have access to this care circle.','nonmember cannot mutate a known task UUID');
select throws_ok($$select public.acknowledge_care_handover((select value::uuid from test_ids where key='circle1'),(select value::uuid from test_ids where key='handover'))$$,
 '42501','You do not have access to this care circle.','nonmember cannot acknowledge a known handover UUID');

reset role;
update auth.users set raw_user_meta_data='{"display_name":"Uninvited","role":"patient"}' where id='10000000-0000-0000-0000-000000000005';
select is((select role from public.profiles where id='10000000-0000-0000-0000-000000000005'),'caregiver','editing auth metadata cannot change server role');
select throws_ok($$update public.handover_task_snapshots set title='Tampered'$$,'P0001','Task snapshots are immutable.','snapshots immutable even through privileged SQL');
select throws_ok($$delete from public.handover_task_snapshots$$,'P0001','Task snapshots are immutable.','snapshots cannot be deleted');
select throws_ok($$update public.handovers set note='Tampered'$$,'P0001','Handover contents are immutable.','notes immutable even through privileged SQL');
select throws_ok($$update public.tasks set title='Changed after completion'$$,'P0001','Completed tasks cannot be changed.','completion record cannot be rewritten');
select set_config('request.jwt.claim.sub','',true);
set local role anon;
select throws_ok($$select * from public.tasks$$,'42501',null,'anonymous reads denied');
select throws_ok($$select public.redeem_circle_invite('00000000000000000000000000000000')$$,'42501',null,'anonymous RPC denied');
reset role;
select * from finish();
rollback;
