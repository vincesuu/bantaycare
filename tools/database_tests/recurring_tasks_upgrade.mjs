import assert from 'node:assert/strict';

// Test migration 007 over actual pre-007 records, then roll back the fixture.
export async function verifyRecurringTasksUpgrade(db, migration) {
  await db.exec(`begin;
    insert into auth.users(id,raw_user_meta_data) values
      ('93000000-0000-0000-0000-000000000001','{"display_name":"Upgrade patient","role":"patient"}'),
      ('93000000-0000-0000-0000-000000000002','{"display_name":"Upgrade sender","role":"caregiver"}'),
      ('93000000-0000-0000-0000-000000000003','{"display_name":"Upgrade recipient","role":"caregiver"}');
    insert into public.care_circles(id,patient_id) values
      ('94000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000001');
    insert into public.memberships(circle_id,user_id)
      select '94000000-0000-0000-0000-000000000001',id from public.profiles where id::text like '93000000-%';
    select set_config('request.jwt.claim.sub','93000000-0000-0000-0000-000000000002',true);
    set local role authenticated;
    select public.save_care_task('94000000-0000-0000-0000-000000000001',null,'Original task','Keep care instructions','2030-01-01T01:00:00.123456Z',auth.uid());
    select public.send_care_handover('94000000-0000-0000-0000-000000000001','93000000-0000-0000-0000-000000000003','Keep original note');
    select public.complete_care_task('94000000-0000-0000-0000-000000000001',(select id from public.tasks where title='Original task'));
    select set_config('request.jwt.claim.sub','93000000-0000-0000-0000-000000000003',true);
    select public.acknowledge_care_handover('94000000-0000-0000-0000-000000000001',(select id from public.handovers where note='Keep original note'));
    reset role;
  `);
  const read = async () => (await db.query("select public.read_care_circle('94000000-0000-0000-0000-000000000001') as data")).rows[0].data;
  const before = await read();
  await db.exec(migration);
  const after = await read();
  let checks = 0;
  const equal = (a,b,label) => { assert.deepEqual(a,b,label); checks++; };
  const withoutRecurrence = rows => rows.map(({recurrence_id,occurrence_date,...rest}) => rest);
  equal(withoutRecurrence(after.tasks), before.tasks,'existing task IDs, completion actors/times and instructions unchanged');
  equal(after.tasks.every(t => t.recurrence_id === null && t.occurrence_date === null),true,'old tasks remain one-off');
  equal(after.handovers,before.handovers,'original notes and acknowledgment identities/times unchanged');
  equal(withoutRecurrence(after.snapshots),before.snapshots,'all original snapshot contents unchanged');
  equal(after.identities,before.identities,'historical identities unchanged');
  equal(after.recurrences,[],'no schedules or fictional recurrence seeding');
  equal((await db.query("select public.sync_care_circle('94000000-0000-0000-0000-000000000001') as data")).rows[0].data,after,'initial authenticated sync does not change old data');
  await db.exec('rollback;');
  console.log(`Recurring tasks upgrade: ${checks} checks passed (existing tasks, completions, handovers, snapshots, identities and sync).`);
}
