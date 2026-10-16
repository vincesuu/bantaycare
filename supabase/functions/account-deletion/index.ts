import { createClient } from 'npm:@supabase/supabase-js@2';
import { DeletionError, requestDeletion } from '../_shared/account_deletion_service.mjs';

const cors = { 'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS', 'Cache-Control': 'no-store' };
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
  if (req.method !== 'POST') return Response.json({message:'Use POST.'},{status:405,headers:cors});
  try {
    const url = Deno.env.get('SUPABASE_URL');
    const publicKey = Deno.env.get('SUPABASE_ANON_KEY');
    const adminKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!url || !publicKey || !adminKey) throw new DeletionError(503,'Account deletion setup is incomplete. Contact support.');
    const options = { auth: {persistSession:false,autoRefreshToken:false} };
    const admin = createClient(url,adminKey,options);
    const token = req.headers.get('Authorization')?.replace(/^Bearer\s+/i,'');
    const body = await req.json();
    const status = await requestDeletion({token,password:body.password,confirmation:body.confirmation}, {
      user: async (jwt: string) => {
        const {data,error} = await admin.auth.getUser(jwt);
        if (error) throw new DeletionError(401,'Sign in again to request deletion.');
        return data.user;
      },
      verifyPassword: async (email: string,password: string) => {
        const auth = createClient(url,publicKey,options);
        const {data,error} = await auth.auth.signInWithPassword({email,password});
        if (error) throw new DeletionError(401,'Password verification failed. Check your password and try again online.');
        // The verification session is never returned/stored; revoke it locally
        // and remotely without signing out the user's existing app session.
        const verified = data.user;
        await auth.auth.signOut({scope:'local'});
        return verified;
      },
      request: async (userId: string) => {
        const {data,error} = await admin.rpc('request_account_deletion',{p_user_id:userId});
        if (error) throw new DeletionError(409,'Deletion was not confirmed. Check your deletion status before retrying.');
        return data;
      },
    });
    return Response.json(status,{headers:cors});
  } catch (error) {
    return Response.json({message:error instanceof DeletionError ? error.message : 'Deletion was not confirmed. Check status before retrying.'},
      {status:error instanceof DeletionError ? error.status : 503,headers:cors});
  }
});
