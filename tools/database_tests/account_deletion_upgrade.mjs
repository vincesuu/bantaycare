import assert from 'node:assert/strict';
export async function verifyAccountDeletionUpgrade(db,migration) {
  await db.exec(`begin;
    insert into auth.users(id,raw_user_meta_data) values
      ('b1000000-0000-0000-0000-000000000001','{"display_name":"Upgrade owner","role":"patient"}'),
      ('b1000000-0000-0000-0000-000000000002','{"display_name":"Upgrade sender","role":"caregiver"}'),
      ('b1000000-0000-0000-0000-000000000003','{"display_name":"Upgrade recipient","role":"caregiver"}');
    insert into public.care_circles(id,patient_id) values('b2000000-0000-0000-0000-000000000001','b1000000-0000-0000-0000-000000000001');
    insert into public.memberships(circle_id,user_id) select 'b2000000-0000-0000-0000-000000000001',id from public.profiles where id::text like 'b100%';
    select set_config('request.jwt.claim.sub','b1000000-0000-0000-0000-000000000002',true);
    select public.save_care_task('b2000000-0000-0000-0000-000000000001',null,'Existing task','Original','2030-01-01T01:02:03.123456Z',auth.uid());
    select public.send_care_handover('b2000000-0000-0000-0000-000000000001','b1000000-0000-0000-0000-000000000003','Original note');
    select public.complete_care_task('b2000000-0000-0000-0000-000000000001',(select id from public.tasks where title='Existing task'));
  `);
  const read=async()=>(await db.query("select public.read_care_circle('b2000000-0000-0000-0000-000000000001') as data")).rows[0].data;
  const before=await read();
  const tables=(await db.query("select tablename from pg_publication_tables where pubname='supabase_realtime' order by tablename")).rows.map(r=>r.tablename);
  await db.exec(migration);
  let count=0;
  const equal=(a,b,label)=>{assert.deepEqual(a,b,label);count++;};
  equal(await read(),before,'existing care IDs, timestamps, history and membership unchanged');
  equal((await db.query("select bool_and(auth_user_id=id and deleted_at is null) as linked from public.profiles")).rows[0].linked,true,'all old Auth links backfilled without changing history IDs');
  equal((await db.query('select count(*)::int as n from public.account_deletions')).rows[0].n,0,'migration never requests/deletes accounts');
  equal((await db.query("select tablename from pg_publication_tables where pubname='supabase_realtime' order by tablename")).rows.map(r=>r.tablename),[...tables,'account_status_updates'].sort(),'existing publication preserved with only minimal account signal added');
  equal((await db.query("select has_function_privilege('authenticated','public.request_account_deletion(uuid)','EXECUTE') as allowed")).rows[0].allowed,false,'user cannot bypass reauthentication');
  equal((await db.query("select has_function_privilege('service_role','public.prepare_account_finalization(uuid,uuid)','EXECUTE') as allowed")).rows[0].allowed,true,'server worker can perform privileged cleanup');
  equal((await db.query("select count(*)::int as n from auth.users where id::text like 'b100%'")).rows[0].n,3,'Auth accounts remain untouched by upgrade');
  await db.exec('rollback;');
  console.log(`Account deletion upgrade: ${count} checks passed (existing care/Auth/history, access grants, publication and no deletion seeding).`);
}
