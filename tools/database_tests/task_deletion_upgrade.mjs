import assert from 'node:assert/strict';

// Run before migration 004, against existing data with the old snapshot FK.
// Rollback restores migration 003 before the runner applies 004 normally.
export async function verifyTaskDeletionUpgrade(db, migration) {
  await db.exec(`
    begin;
    insert into auth.users(id,raw_user_meta_data) values
      ('50000000-0000-0000-0000-000000000001','{"display_name":"Upgrade patient","role":"patient"}'),
      ('50000000-0000-0000-0000-000000000002','{"display_name":"Upgrade caregiver","role":"caregiver"}'),
      ('50000000-0000-0000-0000-000000000003','{"display_name":"Upgrade recipient","role":"caregiver"}');
    insert into public.care_circles(id,patient_id) values
      ('51000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001');
    insert into public.memberships(circle_id,user_id) values
      ('51000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001'),
      ('51000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000002'),
      ('51000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000003');
    select set_config('request.jwt.claim.sub','50000000-0000-0000-0000-000000000002',true);
    set local role authenticated;
    select public.save_care_task('51000000-0000-0000-0000-000000000001',null,
      'Existing pending task','Preserve this','2030-01-02T01:00:00.123456Z','50000000-0000-0000-0000-000000000003');
    select public.save_care_task('51000000-0000-0000-0000-000000000001',null,
      'Existing completed task','Preserve completion','2030-01-03T01:00:00.654321Z','50000000-0000-0000-0000-000000000003');
    select public.send_care_handover('51000000-0000-0000-0000-000000000001',
      '50000000-0000-0000-0000-000000000003','Existing note');
    select public.complete_care_task('51000000-0000-0000-0000-000000000001',
      (select id from public.tasks where title='Existing completed task'));
    select set_config('request.jwt.claim.sub','50000000-0000-0000-0000-000000000003',true);
    select public.acknowledge_care_handover('51000000-0000-0000-0000-000000000001',(select id from public.handovers));
    reset role;
  `);
  const read = async () => (await db.query(
    "select public.read_care_circle('51000000-0000-0000-0000-000000000001') as data"
  )).rows[0].data;
  const before = await read();
  await db.exec(migration);
  assert.deepEqual(await read(), before, 'upgrade preserves every care record/ID/instant, including completion and acknowledgment');
  await db.exec(`
    set local role authenticated;
    select public.delete_care_task('51000000-0000-0000-0000-000000000001',
      (select id from public.tasks where title='Existing pending task'));
  `);
  const after = await read();
  assert.deepEqual(after.snapshots, before.snapshots, 'old snapshots survive live task deletion');
  assert.deepEqual(after.handovers, before.handovers, 'old notes and acknowledgments survive');
  assert.deepEqual(after.tasks, before.tasks.filter(t => t.completed_at !== null), 'only the pending task is removed');
  await db.exec('savepoint protected_completion;');
  await assert.rejects(db.exec(`select public.delete_care_task('51000000-0000-0000-0000-000000000001',
    (select id from public.tasks where title='Existing completed task'))`), /missing or already complete/,
  'pre-upgrade completion cannot be deleted');
  await db.exec('rollback to savepoint protected_completion; rollback;');
  console.log('Task deletion upgrade: 5 checks passed (existing data, snapshots, acknowledgments, pending-only deletion, completed-task protection).');
}
