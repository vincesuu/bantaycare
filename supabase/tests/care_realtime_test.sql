begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();

insert into auth.users(id, email, raw_user_meta_data) values
 ('20000000-0000-0000-0000-000000000001','patient-a@example.test','{"display_name":"Patient A","role":"patient"}'),
 ('20000000-0000-0000-0000-000000000002','patient-b@example.test','{"display_name":"Patient B","role":"patient"}'),
 ('20000000-0000-0000-0000-000000000003','caregiver-a@example.test','{"display_name":"Caregiver A","role":"caregiver"}'),
 ('20000000-0000-0000-0000-000000000004','caregiver-b@example.test','{"display_name":"Caregiver B","role":"caregiver"}'),
 ('20000000-0000-0000-0000-000000000005','caregiver-c@example.test','{"display_name":"Caregiver C","role":"caregiver"}'),
 ('20000000-0000-0000-0000-000000000006','outsider@example.test','{"display_name":"Outsider","role":"caregiver"}');
insert into public.care_circles(id,patient_id) values
 ('21000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001'),
 ('21000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000002');
insert into public.memberships(circle_id,user_id) values
 ('21000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001'),
 ('21000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000002'),
 ('21000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000003'),
 ('21000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000004'),
 ('21000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000004'),
 ('21000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000005');
create temp table realtime_ids(key text primary key, value text);
grant all on realtime_ids to authenticated;

select ok(exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
  and schemaname='public' and tablename='care_circle_updates'), 'refresh signals are published');
select ok((select relrowsecurity from pg_class where oid='public.care_circle_updates'::regclass), 'signals keep RLS enabled');
select ok((select relrowsecurity from pg_class where oid='public.tasks'::regclass), 'tasks keep RLS enabled');
select ok((select relrowsecurity from pg_class where oid='public.memberships'::regclass), 'memberships keep RLS enabled');

select set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000004',true);
set local role authenticated;
select is((select count(*)::int from public.care_circle_updates),2,'a two-circle member can read only their own signals');
select is((select count(*)::int from public.care_circle_updates where user_id<>'20000000-0000-0000-0000-000000000004'),0,'members cannot read other users signals');
insert into realtime_ids values('revision',(select revision::text from public.care_circle_updates where circle_id='21000000-0000-0000-0000-000000000001'));
insert into realtime_ids values('task',public.save_care_task('21000000-0000-0000-0000-000000000001',null,'Check comfort','','2030-01-02T09:00:00Z','20000000-0000-0000-0000-000000000003')::text);
select is((select revision from public.care_circle_updates where circle_id='21000000-0000-0000-0000-000000000001'),
  (select value::bigint+1 from realtime_ids where key='revision'),'task creation signals an update');
update realtime_ids set value=(select revision::text from public.care_circle_updates where circle_id='21000000-0000-0000-0000-000000000001') where key='revision';
select public.save_care_task('21000000-0000-0000-0000-000000000001',(select value::uuid from realtime_ids where key='task'),'Comfort and hydration','','2030-01-02T10:00:00Z','20000000-0000-0000-0000-000000000003');
select is((select revision from public.care_circle_updates where circle_id='21000000-0000-0000-0000-000000000001'),
  (select value::bigint+1 from realtime_ids where key='revision'),'task edits signal an update');
update realtime_ids set value=(select revision::text from public.care_circle_updates where circle_id='21000000-0000-0000-0000-000000000001') where key='revision';
insert into realtime_ids values('handover',public.send_care_handover('21000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000003','Review care')::text);
select is((select revision from public.care_circle_updates where circle_id='21000000-0000-0000-0000-000000000001'),
  (select value::bigint+1 from realtime_ids where key='revision'),'handover creation signals an update');
select throws_ok($$update public.care_circle_updates set revision=0$$,'42501',null,'clients cannot forge signals');
select throws_ok($$select private.bump_circle_updates('21000000-0000-0000-0000-000000000001')$$,'42501',null,'clients cannot call the signal writer');

select set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000003',true);
update realtime_ids set value=(select revision::text from public.care_circle_updates) where key='revision';
select public.acknowledge_care_handover('21000000-0000-0000-0000-000000000001',(select value::uuid from realtime_ids where key='handover'));
select is((select revision from public.care_circle_updates),(select value::bigint+1 from realtime_ids where key='revision'),'acknowledgment signals an update');
select is((select count(*)::int from public.tasks where completed_at is not null),0,'a signal does not complete a task');
update realtime_ids set value=(select revision::text from public.care_circle_updates) where key='revision';
select public.complete_care_task('21000000-0000-0000-0000-000000000001',(select value::uuid from realtime_ids where key='task'));
select is((select revision from public.care_circle_updates),(select value::bigint+1 from realtime_ids where key='revision'),'completion signals an update');
select is((select title from public.handover_task_snapshots),'Comfort and hydration','completion and signals preserve the original snapshot');

select set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000002',true);
select is((select count(*)::int from public.care_circle_updates),1,'another patient sees only their own circle signal');
select is((select count(*)::int from public.care_circle_updates where circle_id='21000000-0000-0000-0000-000000000001'),0,'known circle IDs do not expose signals to another patient');
select set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000006',true);
select is((select count(*)::int from public.care_circle_updates),0,'uninvited caregivers see no signals');

reset role;
insert into realtime_ids values('remaining-revision',(select revision::text from public.care_circle_updates where user_id='20000000-0000-0000-0000-000000000003'));
delete from public.memberships where circle_id='21000000-0000-0000-0000-000000000001' and user_id='20000000-0000-0000-0000-000000000005';
select is((select revision from public.care_circle_updates where user_id='20000000-0000-0000-0000-000000000003'),
  (select value::bigint+1 from realtime_ids where key='remaining-revision'),'membership removal signals remaining members');
select set_config('request.jwt.claim.sub','20000000-0000-0000-0000-000000000005',true);
set local role authenticated;
select is((select count(*)::int from public.care_circle_updates),1,'removed user can receive only their own revocation tombstone');
select is((select is_member from public.care_circle_updates),false,'revocation is an UPDATE signal, not a raw DELETE');
insert into realtime_ids values('revoked-revision',(select revision::text from public.care_circle_updates));
select is((select count(*)::int from public.tasks),0,'revoked users cannot read care records');
select throws_ok($$select public.read_care_circle('21000000-0000-0000-0000-000000000001')$$,'42501',
  'You do not have access to this care circle.','revoked users cannot restore care via RPC');
reset role;
-- Later changes never keep sending circle activity to a removed account.
insert into public.memberships(circle_id,user_id) values ('21000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000006');
select is((select revision from public.care_circle_updates where user_id='20000000-0000-0000-0000-000000000005'),
  (select value::bigint from realtime_ids where key='revoked-revision'),'revoked tombstones do not receive subsequent circle updates');
insert into public.memberships(circle_id,user_id) values ('21000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000005');
select is((select is_member from public.care_circle_updates where user_id='20000000-0000-0000-0000-000000000005'),true,'rejoining restores the member signal');
select set_config('request.jwt.claim.sub','',true);
set local role anon;
select throws_ok($$select * from public.care_circle_updates$$,'42501',null,'anonymous users cannot read refresh signals');
reset role;
select * from finish();
rollback;
