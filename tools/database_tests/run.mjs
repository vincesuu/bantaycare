// Test-only Postgres WASM. Auth is a minimal stub; GoTrue/PostgREST are NOT run.
import { readFile, readdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { PGlite } from '@electric-sql/pglite';
import { verifyRealtimeUpgrade } from './realtime_upgrade.mjs';
import { verifyTaskDeletionUpgrade } from './task_deletion_upgrade.mjs';
import { verifyHandoverCancellationUpgrade } from './handover_cancellation_upgrade.mjs';
import { verifyCaregiverRemovalUpgrade } from './caregiver_removal_upgrade.mjs';
import { verifyRecurringTasksUpgrade } from './recurring_tasks_upgrade.mjs';
import { verifyAccountDeletionUpgrade } from './account_deletion_upgrade.mjs';
import { verifyAccountStatusUpgrade } from './account_status_upgrade.mjs';
import { verifyCircleToolsUpgrade } from './circle_tools_upgrade.mjs';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';
import { pgtap } from '@electric-sql/pglite-pgtap';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const db = new PGlite({ extensions: { pgcrypto, pgtap } });
let failed = false;
try {
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    create schema extensions;
    grant usage on schema public, auth, extensions to anon, authenticated;
    create table auth.users(id uuid primary key, email text, raw_user_meta_data jsonb);
    create function auth.uid() returns uuid language sql stable as
      $$select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid$$;
    grant execute on function auth.uid() to anon, authenticated;
  `);
  for (const name of (await readdir(path.join(root,'supabase/migrations'))).filter(n=>n.endsWith('.sql')).sort()) {
    const migration = await readFile(path.join(root,'supabase/migrations',name),'utf8');
    if (name === '20261011000400_task_deletion.sql') await verifyTaskDeletionUpgrade(db, migration);
    if (name === '20261011000500_handover_cancellation.sql') await verifyHandoverCancellationUpgrade(db, migration);
    if (name === '20261011000600_caregiver_removal.sql') await verifyCaregiverRemovalUpgrade(db, migration);
    if (name === '20261015000700_recurring_tasks.sql') await verifyRecurringTasksUpgrade(db, migration);
    if (name === '20261016000800_account_deletion.sql') await verifyAccountDeletionUpgrade(db, migration);
    if (name === '20261101000900_account_status_guard.sql') await verifyAccountStatusUpgrade(db, migration);
    if (name === '20261101001000_circle_tools.sql') await verifyCircleToolsUpgrade(db, migration);
    await db.exec(migration);
    console.log(`Applied ${name}`);
  }
  for (const name of (await readdir(path.join(root,'supabase/tests'))).filter(n=>n.endsWith('.sql')).sort()) {
    const results = await db.exec(await readFile(path.join(root,'supabase/tests',name),'utf8'));
    for (const result of results) for (const row of result.rows) {
      const value = Object.values(row)[0];
      if (typeof value === 'string' && /^(ok |not ok |1\.\.|#)/.test(value)) {
        console.log(value);
        if (/^(not ok |# Looks like)/.test(value)) failed = true;
      }
    }
  }
  await verifyRealtimeUpgrade(db, await readFile(path.join(root,
    'supabase/migrations/20261011000300_realtime.sql'), 'utf8'));
} catch (error) {
  console.error(error.message);
  if (error.where) console.error(error.where);
  failed = true;
} finally { await db.close(); }
if (failed) process.exitCode = 1;
