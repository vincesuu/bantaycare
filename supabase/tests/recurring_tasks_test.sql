begin;
create extension if not exists pgtap with schema extensions;
set local search_path=public,extensions;
select no_plan();
-- Fictional fixtures; the harness is single-connection, not hosted concurrency.
insert into auth.users(id,raw_user_meta_data) values
 ('91000000-0000-0000-0000-000000000001','{"display_name":"Recurrence owner","role":"patient"}'),
 ('91000000-0000-0000-0000-000000000002','{"display_name":"Caregiver A","role":"caregiver"}'),
 ('91000000-0000-0000-0000-000000000003','{"display_name":"Caregiver B","role":"caregiver"}'),
 ('91000000-0000-0000-0000-000000000004','{"display_name":"Other owner","role":"patient"}'),
 ('91000000-0000-0000-0000-000000000005','{"display_name":"Outsider","role":"caregiver"}');
insert into public.care_circles(id,patient_id) values
 ('92000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000001'),
 ('92000000-0000-0000-0000-000000000002','91000000-0000-0000-0000-000000000004');
insert into public.memberships(circle_id,user_id) values
 ('92000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000001'),
 ('92000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000002'),
 ('92000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000003'),
 ('92000000-0000-0000-0000-000000000002','91000000-0000-0000-0000-000000000004'),
 ('92000000-0000-0000-0000-000000000002','91000000-0000-0000-0000-000000000002');
create temp table recurrence_ids(key text primary key,value text);
grant all on recurrence_ids to authenticated;
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000002',true);
set local role authenticated;
insert into recurrence_ids values
 ('daily',public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Daily care','Original instructions','daily','{}','2030-03-09','02:30','America/New_York','2030-03-11',auth.uid())::text),
 ('fold',public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Fall care','','daily','{}','2030-11-02','01:30','America/New_York','2030-11-04',auth.uid())::text),
 ('weekdays',public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Weekday care','','weekdays','{1,3,7}','2030-01-07','00:15','Asia/Tokyo','2030-01-13',auth.uid())::text),
 ('horizon',public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Horizon care','','daily','{}','2030-01-01','10:00','UTC',null,auth.uid())::text),
 ('other',public.create_recurring_care_task('92000000-0000-0000-0000-000000000002','Other circle','','daily','{}','2030-01-01','10:00','UTC','2030-01-02',auth.uid())::text);
select throws_ok($$select public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Bad','','weekdays','{}','2030-01-01','10:00','UTC',null,auth.uid())$$,'P0001',null,'selected weekdays requires a day');
select throws_ok($$select public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Bad','','weekdays','{0,8}','2030-01-01','10:00','UTC',null,auth.uid())$$,'P0001',null,'invalid ISO weekdays rejected');
select throws_ok($$select public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Bad','','daily','{}','2030-01-02','10:00','UTC','2030-01-01',auth.uid())$$,'P0001',null,'end before start rejected');
select throws_ok($$select public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Bad','','daily','{}','2030-01-02','10:00','Invented/Zone',null,auth.uid())$$,'P0001',null,'invalid zone rejected server-side');
select throws_ok($$select public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Bad','','daily','{}','2030-01-02','10:00','UTC',null,'91000000-0000-0000-0000-000000000005')$$,'P0001',null,'nonmember assignment rejected');
select throws_ok($$select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2030-01-01')$$,'42501',null,'clients cannot control generation clock/horizon');
select throws_ok($$select private.generate_all_care_occurrences()$$,'42501',null,'clients cannot invoke administrator generator');
select throws_ok($$insert into public.task_recurrences(circle_id,title) values('92000000-0000-0000-0000-000000000001','Bypass')$$,'42501',null,'clients cannot bypass recurrence RPC');
reset role;
-- Deterministic clock independent of the test host's date and session zone.
update public.task_recurrences set created_at='2029-01-01Z',generated_through=null;
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2030-01-01T00:00Z');
select is((select count(*)::integer from public.tasks where recurrence_id=(select value::uuid from recurrence_ids where key='horizon')),36,'horizon includes local today through today+35');
select is(private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2030-01-01T00:00Z'),0,'repeated refresh is idempotent');
select is((select max(occurrence_date) from public.tasks where title='Horizon care'),'2030-02-05'::date,'forward horizon is bounded');
select throws_ok($$insert into public.task_occurrences select * from public.task_occurrences limit 1$$,'23505',null,'ledger uniqueness rejects duplicate occurrence');
select ok(position('for update' in lower(pg_get_functiondef('private.generate_care_occurrences(uuid,timestamptz)'::regprocedure)))>0,'generator serializes circle/series with row locks');
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2030-01-06T16:00Z');
select is((select count(*)::integer from public.tasks where title='Weekday care'),3,'selected weekdays and inclusive start/end produce exactly three dates');
select is((select min(occurrence_date) from public.tasks where title='Weekday care'),'2030-01-07'::date,'local start boundary retained');
select is((select max(occurrence_date) from public.tasks where title='Weekday care'),'2030-01-13'::date,'Sunday inclusive end retained');
select is((select scheduled_at from public.tasks where title='Weekday care' and occurrence_date='2030-01-07'),'2030-01-06T15:15Z'::timestamptz,'Tokyo local midnight date converts to previous UTC day');
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2030-03-09T12:00Z');
select is((select count(*)::integer from public.tasks where title='Daily care'),3,'daily end boundary creates one occurrence per date');
select is((select scheduled_at from public.tasks where title='Daily care' and occurrence_date='2030-03-10'),'2030-03-10T07:30Z'::timestamptz,'DST gap shifts 02:30 forward to 03:30');
select is((select scheduled_at from public.tasks where title='Daily care' and occurrence_date='2030-03-11'),'2030-03-11T06:30Z'::timestamptz,'next day returns to 02:30 local daylight time');
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2030-11-02T12:00Z');
select is((select scheduled_at from public.tasks where title='Fall care' and occurrence_date='2030-11-03'),'2030-11-03T06:30Z'::timestamptz,'DST fold chooses later standard-time occurrence');
select is((select count(*)::integer from public.tasks where title='Fall care' and occurrence_date='2030-11-03'),1,'DST fold never creates a second task');
select is((select min(occurrence_date) from public.tasks where title='Horizon care' and occurrence_date>'2030-02-10'),'2030-02-11'::date,'generation continues after its prior cursor without gaps');
insert into public.task_recurrences(circle_id,title,repeat_kind,start_date,local_time,time_zone,assigned_to,created_by,created_at)
values('92000000-0000-0000-0000-000000000001','Catch-up','daily','2030-01-01','10:00','UTC','91000000-0000-0000-0000-000000000002','91000000-0000-0000-0000-000000000002','2029-01-01Z');
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2030-03-09T12:00Z');
select is((select min(occurrence_date) from public.tasks where title='Catch-up'),date '2030-03-09'-30,'new catch-up is bounded to the last 30 days');
insert into recurrence_ids select 'edited',id::text from public.tasks where title='Daily care' and occurrence_date='2030-03-09';
insert into recurrence_ids select 'deleted',id::text from public.tasks where title='Daily care' and occurrence_date='2030-03-10';
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000002',true);
set local role authenticated;
select public.save_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='edited'),'Edited only this one','Changed','2030-03-09T12:00Z',auth.uid());
select public.complete_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='edited'));
select is((select count(*)::integer from public.tasks where recurrence_id=(select value::uuid from recurrence_ids where key='daily') and completed_at is not null),1,'completion belongs only to one occurrence');
select is((select title from public.tasks where title='Daily care' and occurrence_date='2030-03-11'),'Daily care','occurrence edit leaves other titles unchanged');
select public.delete_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='deleted'));
reset role;
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2030-03-09T12:00Z');
select is((select count(*)::integer from public.tasks where id=(select value::uuid from recurrence_ids where key='deleted')),0,'refresh never resurrects a deleted occurrence');
select is((select count(*)::integer from public.task_occurrences where task_id=(select value::uuid from recurrence_ids where key='deleted')),1,'deleted occurrence ledger remains');
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000002',true);
set local role authenticated;
insert into recurrence_ids values ('stopping',public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Stop care','Keep history','daily','{}',(clock_timestamp() at time zone 'UTC')::date+1,'12:00','UTC',(clock_timestamp() at time zone 'UTC')::date+3,auth.uid())::text);
insert into recurrence_ids select 'completed-stop',id::text from public.tasks where title='Stop care' order by scheduled_at limit 1;
select public.complete_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='completed-stop'));
insert into recurrence_ids select 'past-stop',id::text from public.tasks where title='Stop care' and completed_at is null order by scheduled_at limit 1;
select public.save_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='past-stop'),'Stop care','Keep history',clock_timestamp()-interval '1 hour',auth.uid());
insert into recurrence_ids select 'future-stop',id::text from public.tasks where title='Stop care' and completed_at is null and scheduled_at>clock_timestamp() limit 1;
insert into recurrence_ids values ('handover',public.send_care_handover('92000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000003','Immutable recurring history')::text);
insert into recurrence_ids select 'snapshots',jsonb_agg(to_jsonb(s) order by task_id)::text from public.handover_task_snapshots s where handover_id=(select value::uuid from recurrence_ids where key='handover');
select public.stop_recurring_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='stopping'));
select ok((select stopped_by=auth.uid() and stopped_at is not null from public.task_recurrences where id=(select value::uuid from recurrence_ids where key='stopping')),'stop identity/time recorded by server');
select is((select count(*)::integer from public.tasks where recurrence_id=(select value::uuid from recurrence_ids where key='stopping')),2,'stop removes only future unfinished occurrences');
select ok((select completed_at is null from public.tasks where id=(select value::uuid from recurrence_ids where key='past-stop')),'stop preserves earlier unfinished occurrence');
select throws_ok($$select public.complete_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='future-stop'))$$,'P0001',null,'stop wins first: completion cannot resurrect removed future occurrence');
select ok((select completed_by=auth.uid() from public.tasks where id=(select value::uuid from recurrence_ids where key='completed-stop')),'stop preserves completed attribution');
select is((select jsonb_agg(to_jsonb(s) order by task_id) from public.handover_task_snapshots s where handover_id=(select value::uuid from recurrence_ids where key='handover')),(select value::jsonb from recurrence_ids where key='snapshots'),'stop preserves original task snapshots exactly');
select is((select note from public.handovers where id=(select value::uuid from recurrence_ids where key='handover')),'Immutable recurring history','stop preserves handover note');
select ok(exists(select 1 from public.handover_task_snapshots s left join public.tasks t on t.id=s.task_id where s.recurrence_id=(select value::uuid from recurrence_ids where key='stopping') and t.id is null),'snapshots retain removed occurrence IDs for Task deleted');
select throws_ok($$select public.stop_recurring_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='stopping'))$$,'P0001',null,'stop cannot run twice');
select is((public.sync_care_circle('92000000-0000-0000-0000-000000000001')->'recurrences'->0->>'id') is not null,true,'sync returns recurrence metadata');
reset role;
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001',clock_timestamp()+interval '10 days');
select is((select count(*)::integer from public.tasks where recurrence_id=(select value::uuid from recurrence_ids where key='stopping')),2,'generation after stop never recreates future tasks');
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000002','2030-01-01T00:00Z');
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000001',true);
set local role authenticated;
select public.remove_circle_caregiver('92000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000002');
select ok((select bool_and(assigned_to is null) from public.task_recurrences where circle_id='92000000-0000-0000-0000-000000000001'),'removal unassigns every affected template');
select ok((select completed_by='91000000-0000-0000-0000-000000000002' from public.tasks where id=(select value::uuid from recurrence_ids where key='edited')),'removal preserves recurring completion identity');
reset role;
select ok(private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2031-01-01T12:00Z')>0,'generation continues after caregiver removal');
select ok((select bool_and(assigned_to is null) from public.tasks where title='Horizon care' and occurrence_date>='2031-01-01'),'new occurrences never assign removed caregiver');
select ok((select assigned_to='91000000-0000-0000-0000-000000000002' from public.task_recurrences where id=(select value::uuid from recurrence_ids where key='other')),'removal preserves other circle schedule assignment');
select ok(exists(select 1 from public.tasks where title='Other circle' and assigned_to='91000000-0000-0000-0000-000000000002'),'other circle occurrences remain assigned');
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000002',true);
set local role authenticated;
select throws_ok($$select public.sync_care_circle('92000000-0000-0000-0000-000000000001')$$,'42501',null,'removed member cannot sync/generate/read');
select throws_ok($$select public.stop_recurring_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='daily'))$$,'42501',null,'removed member cannot stop a schedule');
select is((select count(*)::integer from public.task_recurrences where circle_id='92000000-0000-0000-0000-000000000001'),0,'RLS hides removed-circle schedules');
select is((select count(*)::integer from public.task_occurrences where circle_id='92000000-0000-0000-0000-000000000001'),0,'RLS hides removed-circle occurrence ledger');
select lives_ok($$select public.sync_care_circle('92000000-0000-0000-0000-000000000002')$$,'removed caregiver still syncs another circle');
select set_config('request.jwt.claim.sub','91000000-0000-0000-0000-000000000005',true);
select throws_ok($$select public.create_recurring_care_task('92000000-0000-0000-0000-000000000001','Bypass','','daily','{}','2030-01-01','10:00','UTC',null,auth.uid())$$,'42501',null,'outsider cannot create schedule');
select throws_ok($$select public.stop_recurring_care_task('92000000-0000-0000-0000-000000000001',(select value::uuid from recurrence_ids where key='horizon'))$$,'42501',null,'outsider cannot stop another circle');
select is((select count(*)::integer from public.task_recurrences),0,'outsider RLS hides all schedules');
reset role;
set local role anon;
select throws_ok($$select public.sync_care_circle('92000000-0000-0000-0000-000000000001')$$,'42501',null,'anonymous sync denied');
select throws_ok($$select public.stop_recurring_care_task('92000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000000')$$,'42501',null,'anonymous stop denied');
reset role;
insert into public.task_recurrences(circle_id,title,repeat_kind,start_date,local_time,time_zone,end_date,created_by,created_at)
values('92000000-0000-0000-0000-000000000001','Year boundary','daily','2031-12-31','23:30','Pacific/Auckland','2032-01-02','91000000-0000-0000-0000-000000000001','2031-01-01Z');
select private.generate_care_occurrences('92000000-0000-0000-0000-000000000001','2031-12-31T00:00Z');
select is((select count(*)::integer from public.tasks where title='Year boundary'),3,'calendar generation crosses month and year boundaries inclusively');
insert into public.memberships(circle_id,user_id) values('92000000-0000-0000-0000-000000000001','91000000-0000-0000-0000-000000000002');
select ok((select assigned_to is null from public.task_recurrences where id=(select value::uuid from recurrence_ids where key='horizon')),'rejoining does not silently restore removed template assignment');
select * from finish();
rollback;
