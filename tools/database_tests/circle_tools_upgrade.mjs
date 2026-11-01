import assert from 'node:assert/strict';

export async function verifyCircleToolsUpgrade(db, migration) {
  await db.exec(`begin;
    insert into auth.users(id,raw_user_meta_data) values
      ('f9100000-0000-0000-0000-000000000001','{"display_name":"Existing owner","role":"patient"}'),
      ('f9100000-0000-0000-0000-000000000002','{"display_name":"Existing caregiver","role":"caregiver"}');
    insert into public.care_circles(id,patient_id,about) values('f9200000-0000-0000-0000-000000000001','f9100000-0000-0000-0000-000000000001','Existing summary');
    insert into public.memberships(circle_id,user_id) select 'f9200000-0000-0000-0000-000000000001',id from public.profiles where id::text like 'f910%';
    select set_config('request.jwt.claim.sub','f9100000-0000-0000-0000-000000000002',true);
    select public.save_care_task('f9200000-0000-0000-0000-000000000001',null,'Existing task','Original text','2030-01-01T01:02:03.123456Z',auth.uid());
  `);
  const read = async () => (await db.query("select public.read_care_circle('f9200000-0000-0000-0000-000000000001') as data")).rows[0].data;
  const before = await read();
  const tables = (await db.query("select tablename from pg_publication_tables where pubname='supabase_realtime' order by tablename")).rows;
  await db.exec(migration);
  const after = await read();
  assert.deepEqual(after.emergency_contacts, []);
  delete after.emergency_contacts;
  assert.deepEqual(after, before, 'all existing IDs, timestamps, care and history preserved');
  assert.equal((await db.query('select count(*)::int as n from public.care_activity')).rows[0].n, 0, 'no invented historical events');
  assert.equal((await db.query('select count(*)::int as n from public.emergency_contacts')).rows[0].n, 0, 'no seeded contacts');
  assert.deepEqual((await db.query("select tablename from pg_publication_tables where pubname='supabase_realtime' order by tablename")).rows, tables, 'existing minimal signals reused without publishing contents');
  await db.exec("select public.complete_care_task('f9200000-0000-0000-0000-000000000001',(select id from public.tasks where title='Existing task'))");
  assert.equal((await db.query("select count(*)::int as n from public.care_activity where kind='task_completed'")).rows[0].n, 1, 'new actions on old tasks record real activity');
  assert.equal((await db.query("select has_table_privilege('authenticated','public.care_activity','UPDATE') as allowed")).rows[0].allowed, false);
  assert.equal((await db.query("select has_function_privilege('anon','public.read_care_report(uuid,date,date,text)','EXECUTE') as allowed")).rows[0].allowed, false);
  await db.exec('rollback;');
  console.log('Circle tools upgrade: 8 checks passed (preserved care, no backfill/seed, publication, new activity and grants).');
}
