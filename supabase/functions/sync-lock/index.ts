import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface SyncLockRequest {
  action: 'acquire' | 'release' | 'status';
  locked_by?: string;
  force?: boolean;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );

    const { action, locked_by, force }: SyncLockRequest = await req.json();
    console.log(`🔒 sync-lock ${action} by ${locked_by || 'unknown'}, force=${force}`);

    if (action === 'acquire') {
      // Use table-based lock to avoid session-bound advisory locks
      if (force) {
        // Forcefully release any existing logical lock
        await supabaseClient.rpc('zp_sync_lock_release');
      }

      const { data, error } = await supabaseClient.rpc('zp_sync_lock_acquire', {
        p_locked_by: locked_by || 'system'
      });
      
      if (error) {
        console.error('acquire error', error);
        return new Response(JSON.stringify({ success: false, error: error.message }), 
          { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
      }
      
      if (!data?.success) {
        return new Response(JSON.stringify({ 
          success: false, 
          locked: true, 
          message: 'Synchronization already in progress',
          current_lock: data?.lock
        }), { status: 409, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
      }
      
      return new Response(JSON.stringify({ 
        success: true, 
        locked: true, 
        lock: data?.lock 
      }), { status: 200, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
    }

    if (action === 'release') {
      const { data, error } = await supabaseClient.rpc('zp_sync_lock_release');
      
      if (error) {
        console.error('release error', error);
        return new Response(JSON.stringify({ success: false, error: error.message }), 
          { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
      }
      
      return new Response(JSON.stringify({ 
        success: true, 
        locked: false, 
        message: data?.message || 'Lock released'
      }), { status: 200, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
    }

    if (action === 'status') {
      const { data, error } = await supabaseClient.rpc('zp_sync_lock_status');
      
      if (error) {
        console.error('status error', error);
        return new Response(JSON.stringify({ success: false, error: error.message }), 
          { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
      }
      
      return new Response(JSON.stringify({ 
        success: true, 
        locked: !!data?.locked, 
        lock: data?.lock 
      }), { status: 200, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
    }

    return new Response(JSON.stringify({ success: false, error: 'Invalid action' }), 
      { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
      
  } catch (error) {
    console.error('❌ Sync lock error:', error);
    return new Response(JSON.stringify({ success: false, error: (error as Error).message }), 
      { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } });
  }
});