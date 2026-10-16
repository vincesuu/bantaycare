import assert from 'node:assert/strict';

// Called only with the runner's isolated, in-memory PGlite instance. Reconstruct
// the pre-Realtime schema to test an upgrade with existing care data/publication.
export async function verifyRealtimeUpgrade(db, migration) {
  const existingTables = (await db.query("select tablename from pg_publication_tables where pubname='supabase_realtime' and tablename<>'care_circle_updates' order by tablename")).rows.map(row=>row.tablename);
  await db.exec(`
    begin;
    drop table public.care_circle_updates;
    drop function private.signal_circle_change() cascade;
    drop function private.bump_circle_updates(uuid);
    create table public.publication_upgrade_probe(id integer primary key);
    alter publication supabase_realtime add table public.publication_upgrade_probe;
    alter publication supabase_realtime set (publish = 'delete');
    savepoint invalid_publication;
  `);
  await assert.rejects(db.exec(migration), /must publish INSERT and UPDATE/, 'unsupported publication options fail visibly');
  await db.exec('rollback to savepoint invalid_publication;');
  assert.equal((await db.query("select to_regclass('public.care_circle_updates') as relation")).rows[0].relation, null, 'publication validation happens before schema changes');
  await db.exec(`
    alter publication supabase_realtime set (publish = 'insert, update');
    insert into auth.users(id,raw_user_meta_data) values
      ('30000000-0000-0000-0000-000000000001','{"display_name":"Upgrade patient","role":"patient"}'),
      ('30000000-0000-0000-0000-000000000002','{"display_name":"Upgrade caregiver","role":"caregiver"}'),
      ('30000000-0000-0000-0000-000000000003','{"display_name":"Upgrade recipient","role":"caregiver"}');
    insert into public.care_circles(id,patient_id) values
      ('31000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001');
    insert into public.memberships(circle_id,user_id) values
      ('31000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001'),
      ('31000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002'),
      ('31000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000003');
    insert into public.tasks(id,circle_id,title,instructions,scheduled_at,assigned_to,created_by,updated_by) values
      ('32000000-0000-0000-0000-000000000001','31000000-0000-0000-0000-000000000001','Existing care','Keep this instruction','2030-01-02T09:30:00Z',
       '30000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000002');
    insert into public.handovers(id,circle_id,sender_id,recipient_id,note,sent_at,acknowledged_by,acknowledged_at) values
      ('33000000-0000-0000-0000-000000000001','31000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',
       '30000000-0000-0000-0000-000000000003','Existing handover','2030-01-02T09:00:00Z','30000000-0000-0000-0000-000000000003','2030-01-02T09:01:00Z');
    insert into public.handover_task_snapshots(handover_id,circle_id,task_id,title,instructions,scheduled_at,assigned_to)
      select '33000000-0000-0000-0000-000000000001',circle_id,id,title,instructions,scheduled_at,assigned_to from public.tasks;
    select set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000003',true);
  `);
  const read = async () => (await db.query(
    "select public.read_care_circle('31000000-0000-0000-0000-000000000001') as data"
  )).rows[0].data;
  const before = await read();
  await db.exec(migration);
  assert.deepEqual(await read(), before, 'upgrade preserves IDs, times, tasks, snapshot and acknowledgment');
  const signals = await db.query('select revision::int, is_member from public.care_circle_updates');
  assert.equal(signals.rows.length, 3, 'existing memberships receive signals');
  assert.ok(signals.rows.every(row => row.revision === 1 && row.is_member), 'backfill contains active signals only');
  const tables = (await db.query("select tablename from pg_publication_tables where pubname='supabase_realtime' order by tablename")).rows.map(row => row.tablename);
  assert.deepEqual(tables, [...existingTables, 'care_circle_updates', 'publication_upgrade_probe'].sort(), 'existing publication tables survive');
  const options = (await db.query("select pubinsert, pubupdate, pubdelete, pubtruncate from pg_publication where pubname='supabase_realtime'")).rows[0];
  assert.deepEqual(options, { pubinsert: true, pubupdate: true, pubdelete: false, pubtruncate: false }, 'publication options survive');
  await db.exec("update public.tasks set title='Changed after upgrade'");
  assert.ok((await db.query('select revision::int from public.care_circle_updates')).rows.every(row => row.revision === 2), 'new triggers work on old tasks');
  await db.exec('rollback;');
  console.log('Realtime upgrade: 8 checks passed (existing data, backfill, publication validation/tables/options, triggers).');
}
