// No secrets/passwords are logged or persisted. Dependencies are injected so
// this lifecycle can be tested without contacting Auth or a real database.
export class DeletionError extends Error {
  constructor(status, message) { super(message); this.status = status; }
}
export async function requestDeletion({ token, password, confirmation }, api) {
  if (!token) throw new DeletionError(401, 'Sign in again to request deletion.');
  if (confirmation !== 'DELETE' || typeof password !== 'string' || !password)
    throw new DeletionError(400, 'Enter your password and type DELETE to confirm.');
  const user = await api.user(token);
  if (!user?.id || !user.email) throw new DeletionError(401, 'Sign in again.');
  const started = Date.now();
  const verified = await api.verifyPassword(user.email, password);
  if (!verified || verified.id !== user.id || Date.now() - started >= 5 * 60 * 1000)
    throw new DeletionError(401, 'Password verification failed or expired. Try again online.');
  // Never accept a user ID, role, requested time or deadline from the client.
  return api.request(user.id);
}
export async function finalizeBatch(api) {
  const jobs = await api.due();
  const results = { completed: 0, deferred: 0, failed: 0 };
  for (const job of jobs) {
    let stage = 'database_cleanup_failed';
    try {
      const prepared = await api.prepare(job.user_id, job.request_id);
      if (!prepared?.ready) { results.deferred++; continue; }
      stage = 'auth_cleanup_failed';
      // Lost Auth responses are retried safely. Only confirmed user-not-found
      // counts as already deleted; transport/permission errors must propagate.
      if (await api.authExists(job.user_id)) await api.deleteAuth(job.user_id);
      stage = 'completion_check_failed';
      if (!await api.complete(job.user_id, job.request_id)) throw new Error('Not complete');
      results.completed++;
    } catch (_) {
      results.failed++;
      try { await api.failure(job.user_id, job.request_id, stage); } catch (_) {
        // No fabricated completion. The due job stays pending/finalizing.
      }
    }
  }
  return results;
}
export function secretMatches(actual, expected) {
  if (!expected || expected.length < 32 || typeof actual !== 'string') return false;
  const a = new TextEncoder().encode(actual), b = new TextEncoder().encode(expected);
  if (a.length !== b.length) return false;
  let difference = 0;
  for (let i=0;i<a.length;i++) difference |= a[i]^b[i];
  return difference === 0;
}
