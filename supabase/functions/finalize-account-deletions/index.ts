import { createClient } from 'npm:@supabase/supabase-js@2';
import { finalizeBatch, secretMatches } from '../_shared/account_deletion_service.mjs';

Deno.serve(async (req) => {
  const headers = {'Cache-Control':'no-store'};
  if (req.method !== 'POST') return Response.json({message:'Use POST.'},{status:405,headers});
  if (!secretMatches(req.headers.get('x-finalizer-secret'),Deno.env.get('ACCOUNT_DELETION_FINALIZER_SECRET')))
    return Response.json({message:'Unauthorized.'},{status:401,headers});
  try {
    const url = Deno.env.get('SUPABASE_URL'), key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!url || !key) throw new Error('Setup required');
    const client = createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
    const rpc = async (name: string, params = {}) => {
      const {data,error} = await client.rpc(name,params);
      if (error) throw new Error('Database operation failed');
      return data;
    };
    const result = await finalizeBatch({
      due: () => rpc('list_due_account_deletions'),
      prepare: (id: string,request: string) => rpc('prepare_account_finalization',{p_user_id:id,p_request_id:request}),
      authExists: async (id: string) => {
        const {data,error} = await client.auth.admin.getUserById(id);
        if (error?.code === 'user_not_found') return false;
        if (error || !data.user) throw new Error('Auth lookup failed');
        return true;
      },
      deleteAuth: async (id: string) => {
        const {error} = await client.auth.admin.deleteUser(id,false); // Hard deletion.
        if (error && error.code !== 'user_not_found') throw new Error('Auth cleanup failed');
      },
      complete: (id: string,request: string) => rpc('complete_account_finalization',{p_user_id:id,p_request_id:request}),
      failure: (id: string,request: string,stage: string) => rpc('record_account_deletion_failure',{p_user_id:id,p_request_id:request,p_failure:stage}),
    });
    return Response.json(result,{status:result.failed ? 503 : 200,headers});
  } catch (_) {
    return Response.json({message:'Finalization failed; pending work must be retried.'},{status:503,headers});
  }
});
