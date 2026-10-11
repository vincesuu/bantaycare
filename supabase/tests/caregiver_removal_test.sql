begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select no_plan();
-- Fictional fixtures; ordered outcomes on one connection, not simultaneous transactions.
insert into auth.users(id,raw_user_meta_data) values
 ('80000000-0000-0000-0000-000000000001','{"display_name":"Owner","role":"patient"}'),
 ('80000000-0000-0000-0000-000000000002','{"display_name":"Other owner","role":"patient"}'),
 ('80000000-0000-0000-0000-000000000003','{"display_name":"Former caregiver","role":"caregiver"}'),
 ('80000000-0000-0000-0000-000000000004','{"display_name":"Remaining caregiver","role":"caregiver"}'),
 ('80000000-0000-0000-0000-000000000005','{"display_name":"Outsider","role":"caregiver"}'),
 ('80000000-0000-0000-0000-000000000006','{"display_name":"Another caregiver","role":"caregiver"}');
insert into public.care_circles(id,patient_id) values
 ('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000001'),
 ('81000000-0000-0000-0000-000000000002','80000000-0000-0000-0000-000000000002');
insert into public.memberships(circle_id,user_id) values
 ('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000001'),
 ('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000003'),
 ('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000004'),
 ('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000006'),
 ('81000000-0000-0000-0000-000000000002','80000000-0000-0000-0000-000000000002'),
 ('81000000-0000-0000-0000-000000000002','80000000-0000-0000-0000-000000000003');
create temp table removal_ids(key text primary key, value text);
grant all on removal_ids to authenticated;
select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000003',true);
set local role authenticated;
insert into removal_ids values
 ('pending',public.save_care_task('81000000-0000-0000-0000-000000000001',null,'Pending care','Keep instructions','2030-01-02T01:00:00.123456Z',auth.uid())::text),
 ('completed',public.save_care_task('81000000-0000-0000-0000-000000000001',null,'Completed care','','2030-01-01T01:00:00Z',auth.uid())::text),
 ('other-task',public.save_care_task('81000000-0000-0000-0000-000000000002',null,'Other circle care','','2030-01-01T01:00:00Z',auth.uid())::text),
 ('outgoing',public.send_care_handover('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000004','Keep sender history')::text),
 ('canceled',public.send_care_handover('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000004','Keep cancellation history')::text);
select public.cancel_care_handover('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='canceled'),'Original cancellation reason');
-- A completion winning before removal must retain its exact attribution/time.
select public.complete_care_task('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='completed'));
select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000004',true);
insert into removal_ids values
 ('incoming',public.send_care_handover('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000003','Recipient will leave')::text),
 ('acknowledged',public.send_care_handover('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000003','Keep acknowledgment history')::text);
select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000003',true);
select public.acknowledge_care_handover('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='acknowledged'));
reset role;
insert into removal_ids select 'completed-row',to_jsonb(t)::text from public.tasks t where id=(select value::uuid from removal_ids where key='completed');
insert into removal_ids select 'other-row',to_jsonb(t)::text from public.tasks t where id=(select value::uuid from removal_ids where key='other-task');
insert into removal_ids select 'handovers',jsonb_agg(to_jsonb(h) order by id)::text from public.handovers h where circle_id='81000000-0000-0000-0000-000000000001';
insert into removal_ids select 'snapshots',jsonb_agg(to_jsonb(s) order by handover_id,task_id)::text from public.handover_task_snapshots s where circle_id='81000000-0000-0000-0000-000000000001';

select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000004',true);
set local role authenticated;
select throws_ok($$select public.remove_circle_caregiver('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000003')$$,'42501',null,'caregiver member cannot remove another caregiver');
select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000005',true);
select throws_ok($$select public.remove_circle_caregiver('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000003')$$,'42501',null,'outsider cannot remove a known caregiver ID');
select is((select count(*)::int from public.circle_identities),0,'outsider cannot enumerate historical identities');
select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000001',true);
select throws_ok($$select public.remove_circle_caregiver('81000000-0000-0000-0000-000000000001',auth.uid())$$,'42501','The patient owner cannot be removed.','owner cannot remove themselves');
select throws_ok($$select public.remove_circle_caregiver('81000000-0000-0000-0000-000000000002','80000000-0000-0000-0000-000000000003')$$,'42501',null,'patient cannot remove a caregiver from another circle');
select throws_ok($$delete from public.memberships where user_id='80000000-0000-0000-0000-000000000003'$$,'42501',null,'clients cannot bypass removal RPC');
select lives_ok($$select public.remove_circle_caregiver('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000003')$$,'patient owner removes caregiver with referenced history');
select is((select count(*)::int from public.memberships where user_id='80000000-0000-0000-0000-000000000003'),0,'removed membership is gone from owner circle');
select ok((select assigned_to is null and completed_at is null from public.tasks where id=(select value::uuid from removal_ids where key='pending')),'pending assignment becomes null');
select is((select instructions from public.tasks where id=(select value::uuid from removal_ids where key='pending')),'Keep instructions','unassignment preserves task instructions');
select is((select to_jsonb(t) from public.tasks t where id=(select value::uuid from removal_ids where key='completed')),(select value::jsonb from removal_ids where key='completed-row'),'completed assignment, actor and timestamps unchanged');
select is((select jsonb_agg(to_jsonb(h) order by id) from public.handovers h),(select value::jsonb from removal_ids where key='handovers'),'sender/recipient, notes, acknowledgments and cancellation unchanged');
select is((select jsonb_agg(to_jsonb(s) order by handover_id,task_id) from public.handover_task_snapshots s),(select value::jsonb from removal_ids where key='snapshots'),'original snapshots remain exact');
select is((select count(*)::int from public.profiles where id='80000000-0000-0000-0000-000000000003'),0,'owner cannot read removed caregiver private profile');
select is((select display_name from public.circle_identities where user_id='80000000-0000-0000-0000-000000000003'),'Former caregiver','minimal historical display identity retained');
select throws_ok($$update public.circle_identities set display_name='Rewrite history'$$,'42501',null,'clients cannot change historical identities');
select throws_ok($$select public.remove_circle_caregiver('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000003')$$,'P0001','This caregiver is no longer a member. Refresh care data.','duplicate removal is not false success');
reset role;
select ok((select not is_member from public.care_circle_updates where circle_id='81000000-0000-0000-0000-000000000001' and user_id='80000000-0000-0000-0000-000000000003'),'existing signal produces removed-user revocation tombstone');
insert into removal_ids select 'tombstone-revision',revision::text from public.care_circle_updates where circle_id='81000000-0000-0000-0000-000000000001' and user_id='80000000-0000-0000-0000-000000000003';
select ok((select is_member from public.care_circle_updates where circle_id='81000000-0000-0000-0000-000000000002' and user_id='80000000-0000-0000-0000-000000000003'),'other circle signal keeps membership');
-- A private profile change must not leak through historical circle reads.
update public.profiles set display_name='Private profile change' where id='80000000-0000-0000-0000-000000000003';
select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000001',true);
set local role authenticated;
select is((select x->>'display_name' from jsonb_array_elements(public.read_care_circle('81000000-0000-0000-0000-000000000001')->'identities') x where x->>'id'='80000000-0000-0000-0000-000000000003'),'Former caregiver','restoration reads retained historical name, not private profile');
select ok((select bool_and((select count(*) from jsonb_object_keys(x))=3) from jsonb_array_elements(public.read_care_circle('81000000-0000-0000-0000-000000000001')->'identities') x),'history returns only id, display name and role');

-- Removal winning first rejects every subsequent actor command in this circle.
select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000003',true);
select throws_ok($$select public.read_care_circle('81000000-0000-0000-0000-000000000001')$$,'42501',null,'removed user cannot restore care data');
select is((select count(*)::int from public.handovers),0,'removed user RLS hides handovers');
select is((select count(*)::int from public.handover_task_snapshots),0,'removed user RLS hides snapshots');
select is((select count(*)::int from public.circle_identities where circle_id='81000000-0000-0000-0000-000000000001'),0,'removed user cannot read even their own historical circle identity');
select throws_ok($$select public.save_care_task('81000000-0000-0000-0000-000000000001',null,'Bypass','','2030-01-01','80000000-0000-0000-0000-000000000004')$$,'42501',null,'removed user cannot create tasks');
select throws_ok($$select public.save_care_task('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='pending'),'Bypass','','2030-01-01','80000000-0000-0000-0000-000000000004')$$,'42501',null,'removed user cannot edit tasks');
select throws_ok($$select public.complete_care_task('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='pending'))$$,'42501',null,'completion after removal is rejected');
select throws_ok($$select public.delete_care_task('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='pending'))$$,'42501',null,'removed user cannot delete tasks');
select throws_ok($$select public.send_care_handover('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000004','Bypass')$$,'42501',null,'removed user cannot send handovers');
select throws_ok($$select public.acknowledge_care_handover('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='incoming'))$$,'42501',null,'removed recipient cannot acknowledge');
select throws_ok($$select public.cancel_care_handover('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='outgoing'),'Bypass')$$,'42501',null,'removed sender cannot cancel');
select throws_ok($$select public.create_circle_invite('81000000-0000-0000-0000-000000000001')$$,'42501',null,'removed user cannot create invites');
select lives_ok($$select public.read_care_circle('81000000-0000-0000-0000-000000000002')$$,'removed user still reads their other circle');
select is((select to_jsonb(t) from public.tasks t where id=(select value::uuid from removal_ids where key='other-task')),(select value::jsonb from removal_ids where key='other-row'),'other circle task stays assigned and unchanged');
select lives_ok($$select public.complete_care_task('81000000-0000-0000-0000-000000000002',(select value::uuid from removal_ids where key='other-task'))$$,'removed user can still write their other circle');

select set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000004',true);
select throws_ok($$select public.save_care_task('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='pending'),'Care','','2030-01-01','80000000-0000-0000-0000-000000000003')$$,'P0001','Assign a caregiver who belongs to this care circle.','stale assignee cannot be assigned by a current member');
select lives_ok($$select public.send_care_handover('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000006','Unassigned snapshot')$$,'new handover can snapshot an unassigned task');
select ok((select s.assigned_to is null from public.handover_task_snapshots s join public.handovers h on h.id=s.handover_id where h.note='Unassigned snapshot'),'new snapshot honestly retains no assignee');
select lives_ok($$select public.cancel_care_handover('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='incoming'),'Recipient left the circle')$$,'member sender can still cancel unavailable-recipient handover');
select lives_ok($$select public.save_care_task('81000000-0000-0000-0000-000000000001',(select value::uuid from removal_ids where key='pending'),'Pending care','Keep instructions','2030-01-02',auth.uid())$$,'remaining member can reassign pending task');
select is((select assigned_to from public.tasks where id=(select value::uuid from removal_ids where key='pending')),auth.uid(),'reassignment targets a current caregiver');
reset role;
select is((select revision::text from public.care_circle_updates where circle_id='81000000-0000-0000-0000-000000000001' and user_id='80000000-0000-0000-0000-000000000003'),(select value from removal_ids where key='tombstone-revision'),'future writes do not leak invalidations to removed user');
set local role anon;
select throws_ok($$select public.remove_circle_caregiver('81000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000004')$$,'42501',null,'anonymous callers cannot remove caregivers');
reset role;
select * from finish();
rollback;
