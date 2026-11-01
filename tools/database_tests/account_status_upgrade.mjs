import assert from 'node:assert/strict';

export async function verifyAccountStatusUpgrade(db, migration) {
  await db.exec(`begin;
    insert into auth.users(id,raw_user_meta_data) values
      ('c9100000-0000-0000-0000-000000000001','{"display_name":"Upgrade patient","role":"patient"}'),
      ('c9100000-0000-0000-0000-000000000002','{"display_name":"Upgrade caregiver","role":"caregiver"}');
    select set_config('request.jwt.claim.sub','c9100000-0000-0000-0000-000000000001',true);
    select public.create_care_circle('Existing summary');
    select public.request_account_deletion('c9100000-0000-0000-0000-000000000002');
  `);
  const snapshot = async () => (await db.query(`select
    (select jsonb_agg(to_jsonb(p) order by id) from public.profiles p) as profiles,
    (select jsonb_agg(to_jsonb(c) order by id) from public.care_circles c) as circles,
    (select jsonb_agg(to_jsonb(j) order by user_id) from public.account_deletions j) as jobs,
    (select jsonb_agg(to_jsonb(s) order by user_id) from public.account_status_updates s) as signals`)).rows[0];
  const before = await snapshot();
  await db.exec(migration);
  assert.deepEqual(await snapshot(), before, 'upgrade preserves care, profiles, jobs and signals');
  const status = (await db.query('select public.get_account_deletion_status() as status')).rows[0].status;
  assert.equal(status.status, 'active', 'existing active account can continue');
  await db.exec("select set_config('request.jwt.claim.sub','c9100000-0000-0000-0000-000000000002',true)");
  assert.equal((await db.query('select public.get_account_deletion_status() as status')).rows[0].status.status, 'pending', 'pending grace state is preserved');
  assert.equal((await db.query("select has_function_privilege('anon','public.get_account_deletion_status()','EXECUTE') as allowed")).rows[0].allowed, false);
  assert.equal((await db.query("select has_function_privilege('authenticated','public.get_account_deletion_status()','EXECUTE') as allowed")).rows[0].allowed, true);
  await db.exec('rollback;');
  console.log('Account status upgrade: 5 checks passed (care/jobs/signals preserved, active/pending status and grants).');
}
