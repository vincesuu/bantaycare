import {test} from 'node:test';
import assert from 'node:assert/strict';
import {requestDeletion,finalizeBatch,secretMatches} from '../../supabase/functions/_shared/account_deletion_service.mjs';

test('request requires a valid session, explicit confirmation and same-user fresh password verification',async()=>{
  const calls=[];
  const api={user:async()=>({id:'own',email:'own@example.test'}),verifyPassword:async(email,password)=>{
    assert.equal(email,'own@example.test');assert.equal(password,'test-password');return {id:'own'};
  },request:async(id)=>{calls.push(id);return {status:'pending'};}};
  assert.equal((await requestDeletion({token:'test-token',password:'test-password',confirmation:'DELETE',user_id:'victim'},api)).status,'pending');
  assert.deepEqual(calls,['own']);
  await assert.rejects(requestDeletion({password:'x',confirmation:'DELETE'},api),e=>e.status===401);
  await assert.rejects(requestDeletion({token:'test-token',password:'x',confirmation:'delete'},api),e=>e.status===400);
  await assert.rejects(requestDeletion({token:'test-token',password:'x',confirmation:'DELETE'},
    {...api,verifyPassword:async()=>({id:'other'})}),e=>e.status===401);
  assert.deepEqual(calls,['own']);
});
test('password reauthentication older than five minutes cannot request deletion',async()=>{
  const original=Date.now;let time=0;let requested=false;
  Date.now=()=>time;
  try {
    await assert.rejects(requestDeletion({token:'t',password:'p',confirmation:'DELETE'},
      {user:async()=>({id:'own',email:'own@example.test'}),verifyPassword:async()=>{time=300000;return {id:'own'};},request:async()=>{requested=true;}}),e=>e.status===401);
    assert.equal(requested,false);
  } finally {Date.now=original;}
});
function fixture(){
  const calls=[];let exists=true;
  return {calls,get exists(){return exists;},api:{
    due:async()=>[{user_id:'own',request_id:'request'}],
    prepare:async()=>{calls.push('prepare');return {ready:true};},
    authExists:async()=>{calls.push('exists');return exists;},
    deleteAuth:async()=>{calls.push('auth-delete');exists=false;},
    complete:async()=>{calls.push('complete');return !exists;},
    failure:async(_id,_request,stage)=>calls.push(stage),
  }};
}
test('finalizer orders database cleanup, Auth cleanup, then verified completion',async()=>{
  const f=fixture();assert.deepEqual(await finalizeBatch(f.api),{completed:1,deferred:0,failed:0});
  assert.deepEqual(f.calls,['prepare','exists','auth-delete','complete']);
});
test('not due, canceled or replaced request never invokes Auth deletion',async()=>{
  const f=fixture();f.api.prepare=async()=>({ready:false});
  assert.deepEqual(await finalizeBatch(f.api),{completed:0,deferred:1,failed:0});assert.deepEqual(f.calls,[]);
});
test('database cleanup failure preserves retry state without contacting Auth',async()=>{
  const f=fixture();f.api.prepare=async()=>{throw new Error('test database failure');};
  assert.equal((await finalizeBatch(f.api)).failed,1);assert.deepEqual(f.calls,['database_cleanup_failed']);
});
test('Auth cleanup failure never reports completion and succeeds on retry',async()=>{
  const f=fixture(),remove=f.api.deleteAuth;
  f.api.deleteAuth=async()=>{throw new Error('test Auth failure');};
  assert.equal((await finalizeBatch(f.api)).completed,0);assert.ok(f.calls.includes('auth_cleanup_failed'));
  assert.ok(!f.calls.includes('complete'));f.api.deleteAuth=remove;
  assert.equal((await finalizeBatch(f.api)).completed,1);
});
test('lost Auth delete response is safely retried without duplicate deletion',async()=>{
  const f=fixture(),remove=f.api.deleteAuth;
  f.api.deleteAuth=async()=>{await remove();throw new Error('lost response');};
  assert.equal((await finalizeBatch(f.api)).failed,1);assert.equal(f.exists,false);
  f.calls.length=0;assert.equal((await finalizeBatch(f.api)).completed,1);
  assert.deepEqual(f.calls,['prepare','exists','complete']);
});
test('Auth lookup transport errors do not mean already deleted',async()=>{
  const f=fixture();f.api.authExists=async()=>{throw new Error('transport');};
  assert.equal((await finalizeBatch(f.api)).failed,1);assert.ok(f.calls.includes('auth_cleanup_failed'));assert.equal(f.exists,true);
});
test('unconfirmed database completion is retried without premature success',async()=>{
  const f=fixture(),complete=f.api.complete;f.api.complete=async()=>false;
  assert.equal((await finalizeBatch(f.api)).completed,0);assert.ok(f.calls.includes('completion_check_failed'));
  f.api.complete=complete;assert.equal((await finalizeBatch(f.api)).completed,1);
});
test('overlapping workers tolerate already-deleted Auth and idempotent completion',async()=>{
  const f=fixture();const results=await Promise.all([finalizeBatch(f.api),finalizeBatch(f.api)]);
  assert.ok(results.every(r=>r.completed===1));assert.equal(f.exists,false);
});
test('dedicated finalizer secret rejects missing, short or mismatched values',()=>{
  assert.equal(secretMatches(null,'a'.repeat(64)),false);
  assert.equal(secretMatches('short','short'),false);
  assert.equal(secretMatches('b'.repeat(64),'a'.repeat(64)),false);
  assert.equal(secretMatches('a'.repeat(64),'a'.repeat(64)),true);
});
