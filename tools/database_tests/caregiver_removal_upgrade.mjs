import assert from 'node:assert/strict';

// Run over real pre-006 rows, including a snapshot-only former assignee.
export async function verifyCaregiverRemovalUpgrade(db, migration) {
  await db.exec(`
    begin;
    insert into auth.users(id,raw_user_meta_data) values
      ('88000000-0000-0000-0000-000000000001','{"display_name":"Upgrade owner","role":"patient"}'),
      ('88000000-0000-0000-0000-000000000002','{"display_name":"Upgrade sender","role":"caregiver"}'),
      ('88000000-0000-0000-0000-000000000003','{"display_name":"Upgrade recipient","role":"caregiver"}'),
      ('88000000-0000-0000-0000-000000000004','{"display_name":"Snapshot-only assignee","role":"caregiver"}');
    insert into public.care_circles(id,patient_id) values
      ('89000000-0000-0000-0000-000000000001','88000000-0000-0000-0000-000000000001');
    insert into public.memberships(circle_id,user_id)
      select '89000000-0000-0000-0000-000000000001',id from public.profiles where id::text like '88000000-%';
    select set_config('request.jwt.claim.sub','88000000-0000-0000-0000-000000000002',true);
    set local role authenticated;
    select public.save_care_task('89000000-0000-0000-0000-000000000001',null,'Pending','','2030-01-02T01:00:00.123456Z','88000000-0000-0000-0000-000000000003');
    select public.save_care_task('89000000-0000-0000-0000-000000000001',null,'Completed','','2030-01-02T01:00:00Z','88000000-0000-0000-0000-000000000003');
    select public.save_care_task('89000000-0000-0000-0000-000000000001',null,'Later deleted','','2030-01-02T01:00:00Z','88000000-0000-0000-0000-000000000004');
    select public.send_care_handover('89000000-0000-0000-0000-000000000001','88000000-0000-0000-0000-000000000003','Acknowledged');
    select public.send_care_handover('89000000-0000-0000-0000-000000000001','88000000-0000-0000-0000-000000000003','Canceled');
    select public.cancel_care_handover('89000000-0000-0000-0000-000000000001',(select id from public.handovers where note='Canceled'),'Keep reason');
    select public.delete_care_task('89000000-0000-0000-0000-000000000001',(select id from public.tasks where title='Later deleted'));
    select set_config('request.jwt.claim.sub','88000000-0000-0000-0000-000000000003',true);
    select public.complete_care_task('89000000-0000-0000-0000-000000000001',(select id from public.tasks where title='Completed'));
    select public.acknowledge_care_handover('89000000-0000-0000-0000-000000000001',(select id from public.handovers where note='Acknowledged'));
    reset role;
    delete from public.memberships where user_id='88000000-0000-0000-0000-000000000004';
  `);
  const read = async () => (await db.query("select public.read_care_circle('89000000-0000-0000-0000-000000000001') as data")).rows[0].data;
  const before = await read();
  await db.exec(migration);
  const after = await read();
  let checks = 0;
  const equal = (a,b,label) => { assert.deepEqual(a,b,label); checks++; };
  equal(after.tasks,before.tasks,'tasks, IDs and timestamp precision survive migration');
  equal(after.handovers,before.handovers,'notes, acknowledgments and cancellations survive migration');
  equal(after.snapshots,before.snapshots,'all original snapshots survive migration');
  equal(after.members,before.members.map(({id,display_name,role})=>({id,display_name,role})), 'current members remain, with only display fields exposed');
  equal(after.identities.length,4,'backfill includes snapshot-only former identity');
  equal(after.identities.find(i=>i.id.endsWith('0004')).display_name,'Snapshot-only assignee','former snapshot assignee keeps historical name');
  await db.exec(`
    select set_config('request.jwt.claim.sub','88000000-0000-0000-0000-000000000001',true);
    set local role authenticated;
    select public.remove_circle_caregiver('89000000-0000-0000-0000-000000000001','88000000-0000-0000-0000-000000000003');
  `);
  const removed = await read();
  equal(removed.tasks.find(t=>t.title==='Pending').assigned_to,null,'pre-upgrade pending assignment can be cleared');
  equal(removed.tasks.find(t=>t.title==='Completed'),before.tasks.find(t=>t.title==='Completed'),'pre-upgrade completion stays exact');
  equal({handovers:removed.handovers,snapshots:removed.snapshots},{handovers:before.handovers,snapshots:before.snapshots},'removal preserves pre-upgrade handover history');
  await db.exec('reset role; rollback;');
  console.log(`Caregiver removal upgrade: ${checks} checks passed (backfill, snapshot-only identity, timestamp precision, completed attribution, immutable history).`);
}
