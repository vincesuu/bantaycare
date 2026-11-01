begin;
create extension if not exists pgtap with schema extensions;
set local search_path=public,extensions;
select no_plan();
insert into auth.users(id,raw_user_meta_data) values
 ('f1000000-0000-0000-0000-000000000001','{"display_name":"Owner One","role":"patient"}'),
 ('f1000000-0000-0000-0000-000000000002','{"display_name":"Owner Two","role":"patient"}'),
 ('f1000000-0000-0000-0000-000000000003','{"display_name":"Caregiver One","role":"caregiver"}'),
 ('f1000000-0000-0000-0000-000000000004','{"display_name":"Caregiver Two","role":"caregiver"}'),
 ('f1000000-0000-0000-0000-000000000005','{"display_name":"Joining Caregiver","role":"caregiver"}');
insert into public.care_circles(id,patient_id) values
 ('f2000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000001'),
 ('f2000000-0000-0000-0000-000000000002','f1000000-0000-0000-0000-000000000002');
insert into public.memberships(circle_id,user_id) values
 ('f2000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000001'),
 ('f2000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000003'),
 ('f2000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000004'),
 ('f2000000-0000-0000-0000-000000000002','f1000000-0000-0000-0000-000000000002');
create temp table tools_ids(key text primary key,value text);
grant all on tools_ids to authenticated;
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000003',true);
set local role authenticated;
select lives_ok($$select public.save_display_name('Renamed Caregiver')$$,'caregiver edits own display name');
select is((select display_name from public.profiles where id=auth.uid()),'Renamed Caregiver','current profile updated');
select is((select role from public.profiles where id=auth.uid()),'caregiver','role stays immutable');
select is((select display_name from public.circle_identities where user_id=auth.uid()),'Caregiver One','historical identity label not rewritten');
select throws_ok($$select public.save_display_name(E' \t ')$$,'P0001',null,'blank display name rejected');
select throws_ok($$update public.profiles set role='patient' where id=auth.uid()$$,'42501',null,'role cannot be changed through table API');
select throws_ok($$select public.save_patient_summary('f2000000-0000-0000-0000-000000000001','Not owner')$$,'42501',null,'caregiver cannot edit summary');
select throws_ok($$select public.save_emergency_contact('f2000000-0000-0000-0000-000000000001',null,'Name','Sibling','09171234567')$$,'42501',null,'caregiver cannot manage contacts');
select throws_ok($$select public.read_care_activity('f2000000-0000-0000-0000-000000000002')$$,'42501',null,'activity RPC denies another circle');
select throws_ok($$select public.read_care_report('f2000000-0000-0000-0000-000000000001',current_date,current_date,'UTC')$$,'42501',null,'member caregiver cannot export reports');
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000001',true);
select lives_ok($$select public.save_display_name('Patient Renamed')$$,'patient edits own name');
select lives_ok($$select public.save_patient_summary('f2000000-0000-0000-0000-000000000001','Updated summary')$$,'patient owner edits summary');
select is((public.read_care_circle('f2000000-0000-0000-0000-000000000001')->'circle'->>'about'),'Updated summary','summary read is consistent');
select throws_ok($$select public.save_patient_summary('f2000000-0000-0000-0000-000000000002','Cross circle')$$,'42501',null,'patient cannot edit another circle');
insert into tools_ids values('contact',public.save_emergency_contact('f2000000-0000-0000-0000-000000000001',null,'Trusted Person','Sibling','+63 (917) 123-4567')::text);
select is(jsonb_array_length(public.read_care_circle('f2000000-0000-0000-0000-000000000001')->'emergency_contacts'),1,'contacts included in verified circle document');
select throws_ok($$select public.save_emergency_contact('f2000000-0000-0000-0000-000000000001',null,'','Sibling','123')$$,'P0001',null,'contact name required');
select throws_ok($$select public.save_emergency_contact('f2000000-0000-0000-0000-000000000001',null,'Name','','123')$$,'P0001',null,'relationship required');
select throws_ok($$select public.save_emergency_contact('f2000000-0000-0000-0000-000000000001',null,'Name','Sibling','*123#')$$,'P0001',null,'USSD/dial sequences rejected');
select lives_ok($$select public.save_emergency_contact('f2000000-0000-0000-0000-000000000001',(select value::uuid from tools_ids where key='contact'),'Updated Person','Neighbor','911')$$,'owner edits a contact');
select throws_ok($$select public.delete_emergency_contact('f2000000-0000-0000-0000-000000000002',(select value::uuid from tools_ids where key='contact'))$$,'42501',null,'contact deletion scoped to owned circle');
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000003',true);
select is((select name from public.emergency_contacts),'Updated Person','current caregiver reads contacts');
select is((select count(*)::int from public.care_activity where circle_id='f2000000-0000-0000-0000-000000000002'),0,'activity table RLS isolates circles');
insert into tools_ids values
 ('task',public.save_care_task('f2000000-0000-0000-0000-000000000001',null,'Original task','Original instructions','2030-01-01T09:00Z',auth.uid())::text),
 ('deleted',public.save_care_task('f2000000-0000-0000-0000-000000000001',null,'Deleted task','Keep snapshot','2030-01-01T10:00Z',auth.uid())::text);
select is((select count(*)::int from public.care_activity where kind='task_created'),2,'new task creation records one event per task');
select is((select actor_id from public.care_activity where entity_id=(select value::uuid from tools_ids where key='task')),auth.uid(),'event actor is server auth.uid');
select throws_ok($$select public.save_care_task('f2000000-0000-0000-0000-000000000001',null,'','Invalid','2030-01-01T09:00Z',auth.uid())$$,'23514',null,'failed task creation rolls back');
select is((select count(*)::int from public.care_activity where kind='task_created'),2,'failed action does not leave an activity event');
select public.save_care_task('f2000000-0000-0000-0000-000000000001',(select value::uuid from tools_ids where key='task'),'Edited task','New instructions','2030-01-01T11:00Z',auth.uid());
select is((select count(*)::int from public.care_activity where kind='task_edited'),1,'task edit records an event');
insert into tools_ids values('handover',public.send_care_handover('f2000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000004','Caregiver One in unchanged free text')::text);
select is((select count(*)::int from public.care_activity where kind='handover_created'),1,'handover creation records an event');
select public.complete_care_task('f2000000-0000-0000-0000-000000000001',(select value::uuid from tools_ids where key='task'));
select is((select count(*)::int from public.care_activity where kind='task_completed'),1,'completion records one event');
select throws_ok($$select public.complete_care_task('f2000000-0000-0000-0000-000000000001',(select value::uuid from tools_ids where key='task'))$$,'P0001',null,'duplicate completion rejected');
select is((select count(*)::int from public.care_activity where kind='task_completed'),1,'duplicate completion adds no event');
select public.delete_care_task('f2000000-0000-0000-0000-000000000001',(select value::uuid from tools_ids where key='deleted'));
select is((select count(*)::int from public.care_activity where kind='task_deleted'),1,'new deletion has a recorded event');
select is((select count(*)::int from public.handover_task_snapshots where task_id=(select value::uuid from tools_ids where key='deleted')),1,'deleted task original snapshot preserved');
select throws_ok($$delete from public.care_activity$$,'42501',null,'normal client cannot delete activity');
select throws_ok($$update public.care_activity set details='{}'$$,'42501',null,'normal client cannot rewrite events');
select throws_ok($$insert into public.care_activity(circle_id,kind,entity_id) values('f2000000-0000-0000-0000-000000000001','task_deleted',gen_random_uuid())$$,'42501',null,'client cannot fabricate history');
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000004',true);
select public.acknowledge_care_handover('f2000000-0000-0000-0000-000000000001',(select value::uuid from tools_ids where key='handover'));
select is((select count(*)::int from public.care_activity where kind='handover_acknowledged'),1,'acknowledgment event recorded');
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000003',true);
insert into tools_ids values('canceled',public.send_care_handover('f2000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000004','Original canceled note')::text);
select public.cancel_care_handover('f2000000-0000-0000-0000-000000000001',(select value::uuid from tools_ids where key='canceled'),'Plan changed');
select is((select count(*)::int from public.care_activity where kind='handover_canceled'),1,'cancellation records one event');
insert into tools_ids values('recurrence',public.create_recurring_care_task('f2000000-0000-0000-0000-000000000001','Repeating','','daily','{}',current_date+1,'09:00','UTC',current_date+2,auth.uid())::text);
select public.stop_recurring_care_task('f2000000-0000-0000-0000-000000000001',(select value::uuid from tools_ids where key='recurrence'));
select is((select count(*)::int from public.care_activity where kind='recurrence_stopped'),1,'stop repeating records one event');
select throws_ok($$select public.read_care_activity('f2000000-0000-0000-0000-000000000001',now(),null)$$,'P0001',null,'partial pagination cursor rejected');
insert into tools_ids values('page',public.read_care_activity('f2000000-0000-0000-0000-000000000001',null,null,2)::text);
select is(jsonb_array_length((select value::jsonb->'events' from tools_ids where key='page')),3,'activity RPC returns page plus one lookahead');
insert into tools_ids values('page2',public.read_care_activity('f2000000-0000-0000-0000-000000000001',
  (select (value::jsonb->'events'->1->>'recorded_at')::timestamptz from tools_ids where key='page'),
  (select (value::jsonb->'events'->1->>'id')::bigint from tools_ids where key='page'),2)::text);
select isnt((select value::jsonb->'events'->0->>'id' from tools_ids where key='page'),(select value::jsonb->'events'->0->>'id' from tools_ids where key='page2'),'older page does not duplicate first event');
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000001',true);
insert into tools_ids values('invite',public.create_circle_invite('f2000000-0000-0000-0000-000000000001')->>'code');
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000005',true);
select public.redeem_circle_invite((select value from tools_ids where key='invite'));
select is((select actor_id from public.care_activity where kind='caregiver_joined' and target_id=auth.uid()),auth.uid(),'invite redemption records authenticated joining caregiver');
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000001',true);
select public.remove_circle_caregiver('f2000000-0000-0000-0000-000000000001','f1000000-0000-0000-0000-000000000005');
select is((select actor_id from public.care_activity where kind='caregiver_removed' and target_id='f1000000-0000-0000-0000-000000000005'),auth.uid(),'removal records actual patient actor');
select throws_ok($$select public.read_care_report('f2000000-0000-0000-0000-000000000002',current_date,current_date,'UTC')$$,'42501',null,'owner report denied for another circle');
select throws_ok($$select public.read_care_report('f2000000-0000-0000-0000-000000000001',current_date,current_date-1,'UTC')$$,'P0001',null,'reversed report period rejected');
select throws_ok($$select public.read_care_report('f2000000-0000-0000-0000-000000000001',current_date,current_date+366,'UTC')$$,'P0001',null,'oversized report period rejected');
select throws_ok($$select public.read_care_report('f2000000-0000-0000-0000-000000000001',current_date,current_date,'Invalid/Zone')$$,'P0001',null,'invalid report zone rejected');
insert into tools_ids values('report',public.read_care_report('f2000000-0000-0000-0000-000000000001',current_date,current_date,'UTC')::text);
select is((select value::jsonb->'data'->'circle'->>'patient_id' from tools_ids where key='report'),auth.uid()::text,'report includes correct patient');
select is((select value::jsonb->>'time_zone' from tools_ids where key='report'),'UTC','report records explicit time zone');
select ok((select value::jsonb->>'verified_at' is not null from tools_ids where key='report'),'report verification time comes from server');
select is(jsonb_array_length((select value::jsonb->'data'->'handovers' from tools_ids where key='report')),2,'report includes sent-period handover history');
select ok(not (select value::jsonb->'data' ? 'emergency_contacts' from tools_ids where key='report'),'report excludes emergency contact phone data');
select ok(not exists(select 1 from jsonb_array_elements((select value::jsonb->'snapshot_current_tasks' from tools_ids where key='report')) t where t ? 'instructions'),'current status lookups exclude unrelated live task instructions');
select ok(exists(select 1 from jsonb_array_elements((select value::jsonb->'data'->'snapshots' from tools_ids where key='report')) s where s->>'task_id'=(select value from tools_ids where key='deleted')),'report retains deleted task snapshot');
select ok(not exists(select 1 from jsonb_array_elements((select value::jsonb->'snapshot_current_tasks' from tools_ids where key='report')) t where t->>'id'=(select value from tools_ids where key='deleted')),'missing current task can be labeled Task deleted without invented attribution');
select public.save_care_task('f2000000-0000-0000-0000-000000000001',null,'DST start','','2030-03-10T08:00:00Z','f1000000-0000-0000-0000-000000000004');
select public.save_care_task('f2000000-0000-0000-0000-000000000001',null,'DST end inside','','2030-03-11T06:59:59Z','f1000000-0000-0000-0000-000000000004');
select public.save_care_task('f2000000-0000-0000-0000-000000000001',null,'Next local day','','2030-03-11T07:00:00Z','f1000000-0000-0000-0000-000000000004');
select is(jsonb_array_length(public.read_care_report('f2000000-0000-0000-0000-000000000001','2030-03-10','2030-03-10','America/Los_Angeles')->'data'->'tasks'),2,'report respects DST local calendar boundaries and exclusive next midnight');
reset role;
select throws_ok($$delete from public.care_activity where circle_id='f2000000-0000-0000-0000-000000000001'$$,'P0001',null,'even privileged SQL cannot delete history without cleanup capability');
select public.request_account_deletion('f1000000-0000-0000-0000-000000000003');
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000003',true);
set local role authenticated;
select throws_ok($$select public.save_display_name('Bypass pending')$$,'42501',null,'pending account cannot edit profile');
select throws_ok($$select public.read_care_activity('f2000000-0000-0000-0000-000000000001')$$,'42501',null,'removed/pending caregiver cannot read timeline');
select is((select count(*)::int from public.emergency_contacts),0,'removed/pending caregiver cannot read contacts');
reset role;
-- Isolated test data only: simulate the natural deadline, never hosted accounts.
update public.account_deletions set requested_at=now()-interval '8 days',delete_after=now()-interval '1 day'
  where user_id='f1000000-0000-0000-0000-000000000003';
select public.prepare_account_finalization(user_id,request_id) from public.account_deletions where user_id='f1000000-0000-0000-0000-000000000003';
select set_config('request.jwt.claim.sub','f1000000-0000-0000-0000-000000000001',true);
set local role authenticated;
select ok(exists(select 1 from jsonb_array_elements(public.read_care_activity('f2000000-0000-0000-0000-000000000001',null,null,50)->'events') e
  where e->>'actor_id'='f1000000-0000-0000-0000-000000000003' and e->>'actor_name'='Deleted caregiver'),'retained structured activity actor is anonymized through circle identity');
select is((select note from public.handovers where id=(select value::uuid from tools_ids where key='handover')),'Caregiver One in unchanged free text','free-text history is not falsely anonymized');
reset role;
select public.request_account_deletion('f1000000-0000-0000-0000-000000000001');
set local role authenticated;
select is((select count(*)::int from public.emergency_contacts),0,'patient suspension denies contact reads');
select throws_ok($$select public.read_care_report('f2000000-0000-0000-0000-000000000001',current_date,current_date,'UTC')$$,'42501',null,'suspended owner cannot export');
select public.cancel_account_deletion();
select is((select count(*)::int from public.emergency_contacts),1,'cancellation restores existing authorized contact access');
reset role;
select public.request_account_deletion('f1000000-0000-0000-0000-000000000001');
update public.account_deletions set requested_at=now()-interval '8 days',delete_after=now()-interval '1 day'
  where user_id='f1000000-0000-0000-0000-000000000001';
select public.prepare_account_finalization(user_id,request_id) from public.account_deletions where user_id='f1000000-0000-0000-0000-000000000001';
select is((select count(*)::int from public.emergency_contacts where circle_id='f2000000-0000-0000-0000-000000000001'),0,'patient cleanup removes contacts');
select is((select count(*)::int from public.care_activity where circle_id='f2000000-0000-0000-0000-000000000001'),0,'patient cleanup removes activity with scoped capability');
select is((select count(*)::int from public.care_circles where id='f2000000-0000-0000-0000-000000000002'),1,'other circle survives account cleanup');
set local role anon;
select throws_ok($$select public.read_care_activity('f2000000-0000-0000-0000-000000000002')$$,'42501',null,'anonymous activity denied');
select throws_ok($$select public.save_display_name('Anonymous')$$,'42501',null,'anonymous profile edits denied');
reset role;
select * from finish();
rollback;
