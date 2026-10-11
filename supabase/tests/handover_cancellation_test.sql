begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();

-- Fictional accounts and ordered competing outcomes, all rolled back.
-- PGlite has one connection: simultaneous transactions require hosted testing.
insert into auth.users(id,raw_user_meta_data) values
 ('60000000-0000-0000-0000-000000000001','{"display_name":"Patient","role":"patient"}'),
 ('60000000-0000-0000-0000-000000000002','{"display_name":"Sender","role":"caregiver"}'),
 ('60000000-0000-0000-0000-000000000003','{"display_name":"Recipient","role":"caregiver"}'),
 ('60000000-0000-0000-0000-000000000004','{"display_name":"Other member","role":"caregiver"}'),
 ('60000000-0000-0000-0000-000000000005','{"display_name":"Outsider","role":"caregiver"}'),
 ('60000000-0000-0000-0000-000000000006','{"display_name":"Other patient","role":"patient"}');
insert into public.care_circles(id,patient_id) values
 ('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000001'),
 ('61000000-0000-0000-0000-000000000002','60000000-0000-0000-0000-000000000006');
insert into public.memberships(circle_id,user_id) values
 ('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000001'),
 ('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000002'),
 ('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000003'),
 ('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000004'),
 ('61000000-0000-0000-0000-000000000002','60000000-0000-0000-0000-000000000002');
create temp table cancellation_ids(key text primary key, value text);
grant all on cancellation_ids to authenticated;
select set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000002',true);
set local role authenticated;
select public.save_care_task('61000000-0000-0000-0000-000000000001',null,
 'Keep pending','Original instructions','2030-01-02T01:00:00.123456Z','60000000-0000-0000-0000-000000000003');
insert into cancellation_ids values
 ('cancel',public.send_care_handover('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000003','Original canceled note')::text),
 ('ack',public.send_care_handover('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000003','Original acknowledged note')::text),
 ('removed',public.send_care_handover('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000003','Former sender membership')::text);
insert into cancellation_ids select 'snapshots',jsonb_agg(to_jsonb(s) order by handover_id,task_id)::text from public.handover_task_snapshots s;
insert into cancellation_ids select 'tasks',jsonb_agg(to_jsonb(t) order by id)::text from public.tasks t;
insert into cancellation_ids select 'original',to_jsonb(h)::text from public.handovers h where id=(select value::uuid from cancellation_ids where key='cancel');
reset role;

select set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000005',true);
set local role authenticated;
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),'Reason')$$,
 '42501','You do not have access to this care circle.','outsider cannot cancel a known handover ID');
select is((select count(*)::int from public.handovers),0,'RLS still hides handovers from outsiders');
select set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000001',true);
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),'Reason')$$,
 '42501',null,'patient owner cannot cancel another sender handover');
select set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000003',true);
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),'Reason')$$,
 '42501',null,'recipient cannot cancel');
select set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000004',true);
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),'Reason')$$,
 '42501',null,'another caregiver member cannot cancel');
select set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000002',true);
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000002',(select value::uuid from cancellation_ids where key='cancel'),'Reason')$$,
 '42501',null,'sender cannot use a different authorized circle');
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',gen_random_uuid(),'Reason')$$,
 '42501',null,'missing handover is not false success');
select throws_ok($$update public.handovers set canceled_by=auth.uid(),canceled_at=now(),cancellation_reason='Bypass'$$,
 '42501',null,'authenticated direct writes cannot bypass RPC');
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),null)$$,
 'P0001','Enter a cancellation reason (1-2000 characters).','null reason rejected');
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),'   ')$$,
 'P0001','Enter a cancellation reason (1-2000 characters).','blank reason rejected');
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),E'\t\n\r')$$,
 'P0001','Enter a cancellation reason (1-2000 characters).','whitespace-only reason rejected');
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),repeat('a',2001))$$,
 'P0001','Enter a cancellation reason (1-2000 characters).','oversized reason rejected');
select is((select to_jsonb(h) from public.handovers h where id=(select value::uuid from cancellation_ids where key='cancel')),
 (select value::jsonb from cancellation_ids where key='original'),'failed writes preserve all handover fields');
reset role;
insert into cancellation_ids select 'revisions',jsonb_object_agg(user_id,revision)::text from public.care_circle_updates where circle_id='61000000-0000-0000-0000-000000000001';
insert into cancellation_ids values('before-time',clock_timestamp()::text);
set local role authenticated;
select lives_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),'  Sent to the wrong caregiver.  ')$$,
 'original sender member can cancel once');
select is((select canceled_by from public.handovers where id=(select value::uuid from cancellation_ids where key='cancel')),auth.uid(),'actor comes from auth.uid');
select ok((select canceled_at between (select value::timestamptz from cancellation_ids where key='before-time') and clock_timestamp()
 from public.handovers where id=(select value::uuid from cancellation_ids where key='cancel')),'cancellation time recorded by server');
select is((select cancellation_reason from public.handovers where id=(select value::uuid from cancellation_ids where key='cancel')),
 'Sent to the wrong caregiver.','server stores trimmed reason');
select is((select to_jsonb(h)-'canceled_by'-'canceled_at'-'cancellation_reason' from public.handovers h where id=(select value::uuid from cancellation_ids where key='cancel')),
 (select value::jsonb-'canceled_by'-'canceled_at'-'cancellation_reason' from cancellation_ids where key='original'),'all original handover contents unchanged');
select is((select jsonb_agg(to_jsonb(s) order by handover_id,task_id) from public.handover_task_snapshots s),
 (select value::jsonb from cancellation_ids where key='snapshots'),'immutable snapshot IDs, contents, assignments and instants preserved');
select is((select jsonb_agg(to_jsonb(t) order by id) from public.tasks t),
 (select value::jsonb from cancellation_ids where key='tasks'),'cancellation does not complete, edit or delete tasks');
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'),'Again')$$,
 '42501',null,'duplicate cancellation rejected');
select set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000003',true);
select throws_ok($$select public.acknowledge_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='cancel'))$$,
 'P0001','This handover was canceled and cannot be acknowledged.','cancel wins: competing acknowledgment rejected');
select is((select acknowledged_at from public.handovers where id=(select value::uuid from cancellation_ids where key='cancel')),null::timestamptz,'canceled record never becomes acknowledged');
select ok(exists(select 1 from jsonb_array_elements(public.read_care_circle('61000000-0000-0000-0000-000000000001')->'handovers') h
 where h->>'id'=(select value from cancellation_ids where key='cancel') and h->>'cancellation_reason'='Sent to the wrong caregiver.'),
 'recipient restart read restores cancellation and history');
select lives_ok($$select public.acknowledge_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='ack'))$$,
 'recipient can acknowledge another awaiting handover');
insert into cancellation_ids select 'ack-record',to_jsonb(h)::text from public.handovers h where id=(select value::uuid from cancellation_ids where key='ack');
select throws_ok($$select public.acknowledge_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='ack'))$$,
 '42501',null,'duplicate acknowledgment rejected');
select set_config('request.jwt.claim.sub','60000000-0000-0000-0000-000000000002',true);
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='ack'),'Too late')$$,
 '42501',null,'acknowledgment wins: competing cancellation rejected');
select is((select to_jsonb(h) from public.handovers h where id=(select value::uuid from cancellation_ids where key='ack')),
 (select value::jsonb from cancellation_ids where key='ack-record'),'failed cancellation preserves original acknowledgment');
reset role;
select ok((select bool_and(revision > ((select value::jsonb from cancellation_ids where key='revisions')->>user_id::text)::bigint)
 from public.care_circle_updates where circle_id='61000000-0000-0000-0000-000000000001' and is_member),
 'existing UPDATE signals invalidate patient and all caregiver views');
select throws_ok($$update public.handovers set cancellation_reason='Rewrite' where id=(select value::uuid from cancellation_ids where key='cancel')$$,
 'P0001','A resolved handover cannot be changed again.','cancellation reason cannot be rewritten even by privileged updates');
select throws_ok($$update public.handovers set canceled_at=now() where id=(select value::uuid from cancellation_ids where key='cancel')$$,
 'P0001','A resolved handover cannot be changed again.','cancellation timestamp is immutable');
select throws_ok($$update public.handovers set canceled_by='60000000-0000-0000-0000-000000000003' where id=(select value::uuid from cancellation_ids where key='cancel')$$,
 'P0001','A resolved handover cannot be changed again.','cancellation actor is immutable');
select throws_ok($$update public.handovers set note='Rewrite' where id=(select value::uuid from cancellation_ids where key='cancel')$$,
 'P0001','Handover contents are immutable.','original note remains immutable');
select throws_ok($$delete from public.handovers where id=(select value::uuid from cancellation_ids where key='cancel')$$,
 'P0001','Handover history cannot be deleted.','canceled handover cannot be deleted');
select throws_ok($$update public.handover_task_snapshots set title='Rewrite'$$,
 'P0001','Task snapshots are immutable.','snapshot guards survive migration');
select throws_ok($$insert into public.handovers(circle_id,sender_id,recipient_id,note,acknowledged_by,acknowledged_at,canceled_by,canceled_at,cancellation_reason)
 values('61000000-0000-0000-0000-000000000001','60000000-0000-0000-0000-000000000002','60000000-0000-0000-0000-000000000003','Invalid',
 '60000000-0000-0000-0000-000000000003',now(),'60000000-0000-0000-0000-000000000002',now(),'Reason')$$,
 '23514',null,'database constraint rejects mixed terminal states even on privileged INSERT');

-- Test an administratively removed original sender. Existing membership FKs
-- normally prevent removing referenced members. Drop only in this rolled-back
-- fixture to prove the RPC independently checks current membership.
alter table public.handovers drop constraint handovers_circle_id_sender_id_fkey;
alter table public.tasks drop constraint tasks_circle_id_created_by_fkey;
alter table public.tasks drop constraint tasks_circle_id_updated_by_fkey;
delete from public.memberships where circle_id='61000000-0000-0000-0000-000000000001' and user_id='60000000-0000-0000-0000-000000000002';
set local role authenticated;
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',(select value::uuid from cancellation_ids where key='removed'),'Removed sender')$$,
 '42501','You do not have access to this care circle.','original sender without membership cannot cancel');
select is((select count(*)::int from public.handovers where circle_id='61000000-0000-0000-0000-000000000001'),0,'removed sender cannot read history');
reset role;
select set_config('request.jwt.claim.sub','',true);
set local role anon;
select throws_ok($$select public.cancel_care_handover('61000000-0000-0000-0000-000000000001',gen_random_uuid(),'Reason')$$,
 '42501',null,'anonymous execution denied');
reset role;
select * from finish();
rollback;
