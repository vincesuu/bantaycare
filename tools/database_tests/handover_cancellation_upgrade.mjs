import assert from 'node:assert/strict';

// Exercise migration 005 over existing pending/acknowledged history, then
// rollback both fixture and migration before the normal fresh-install run.
export async function verifyHandoverCancellationUpgrade(db, migration) {
  await db.exec(`
    begin;
    insert into auth.users(id,raw_user_meta_data) values
      ('70000000-0000-0000-0000-000000000001','{"display_name":"Upgrade patient","role":"patient"}'),
      ('70000000-0000-0000-0000-000000000002','{"display_name":"Upgrade sender","role":"caregiver"}'),
      ('70000000-0000-0000-0000-000000000003','{"display_name":"Upgrade recipient","role":"caregiver"}');
    insert into public.care_circles(id,patient_id) values
      ('71000000-0000-0000-0000-000000000001','70000000-0000-0000-0000-000000000001');
    insert into public.memberships(circle_id,user_id) values
      ('71000000-0000-0000-0000-000000000001','70000000-0000-0000-0000-000000000001'),
      ('71000000-0000-0000-0000-000000000001','70000000-0000-0000-0000-000000000002'),
      ('71000000-0000-0000-0000-000000000001','70000000-0000-0000-0000-000000000003');
    select set_config('request.jwt.claim.sub','70000000-0000-0000-0000-000000000002',true);
    set local role authenticated;
    select public.save_care_task('71000000-0000-0000-0000-000000000001',null,
      'Existing task','Original details','2030-01-02T01:00:00.123456Z','70000000-0000-0000-0000-000000000003');
    select public.send_care_handover('71000000-0000-0000-0000-000000000001',
      '70000000-0000-0000-0000-000000000003','Existing pending note');
    select public.send_care_handover('71000000-0000-0000-0000-000000000001',
      '70000000-0000-0000-0000-000000000003','Existing acknowledged note');
    select set_config('request.jwt.claim.sub','70000000-0000-0000-0000-000000000003',true);
    select public.acknowledge_care_handover('71000000-0000-0000-0000-000000000001',
      (select id from public.handovers where note='Existing acknowledged note'));
    reset role;
  `);
  const read = async () => (await db.query(
    "select public.read_care_circle('71000000-0000-0000-0000-000000000001') as data"
  )).rows[0].data;
  const before = await read();
  await db.exec(migration);
  const expected = { ...before, handovers: before.handovers.map(h => ({
    ...h, canceled_by: null, canceled_at: null, cancellation_reason: null,
  })) };
  assert.deepEqual(await read(), expected, 'upgrade preserves all prior data and adds only null cancellation fields');
  await db.exec(`
    select set_config('request.jwt.claim.sub','70000000-0000-0000-0000-000000000002',true);
    set local role authenticated;
    savepoint acknowledged;
  `);
  await assert.rejects(db.exec(`select public.cancel_care_handover('71000000-0000-0000-0000-000000000001',
    (select id from public.handovers where note='Existing acknowledged note'),'Too late')`), /Only the sender can cancel an awaiting/);
  await db.exec(`
    rollback to savepoint acknowledged;
    select public.cancel_care_handover('71000000-0000-0000-0000-000000000001',
      (select id from public.handovers where note='Existing pending note'),'Replaced by a newer plan');
  `);
  const after = await read();
  assert.deepEqual(after.snapshots, before.snapshots, 'pre-upgrade snapshots remain unchanged');
  assert.deepEqual(after.tasks, before.tasks, 'tasks are not changed by cancellation');
  assert.deepEqual(after.handovers.find(h => h.acknowledged_at !== null),
    expected.handovers.find(h => h.acknowledged_at !== null), 'prior acknowledgment ID/time preserved');
  const canceled = after.handovers.find(h => h.canceled_at !== null);
  assert.ok(canceled && canceled.canceled_by === '70000000-0000-0000-0000-000000000002'
    && canceled.cancellation_reason === 'Replaced by a newer plan', 'existing pending record supports cancellation');
  await db.exec('reset role; rollback;');
  console.log('Handover cancellation upgrade: 6 checks passed (existing data, prior acknowledgment protection, snapshots, tasks, acknowledgment preservation, pending cancellation).');
}
