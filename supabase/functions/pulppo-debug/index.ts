import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  const supabaseClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  );

  try {
    console.log('🔍 Starting debug check...');

    // Check lock status
    const lockStatusRes = await supabaseClient.rpc('zp_lock_status');
    const lockWorks = !lockStatusRes.error;
    const lockStatus = lockStatusRes.data?.lock;

    // Check staging via existence check
    const hasStageRes = await supabaseClient.rpc('zp_sync_has_stage');
    const stagingExists = !hasStageRes.error && !!hasStageRes.data;

    // Test Pulppo connectivity (quick GET)
    let pulppoReachable = false;
    let pulppoCount = 0;
    try {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), 10000);

      const response = await fetch(
        'https://metabase.pulppo.ar/public/question/a22d513f-4483-4732-b076-7fe2aaf85f4a.json',
        {
          method: 'GET',
          headers: { 'Accept': 'application/json' },
          signal: controller.signal
        }
      );
      clearTimeout(timeoutId);
      
      if (response.ok) {
        pulppoReachable = true;
        try {
          const preview = await response.clone().json();
          pulppoCount = Array.isArray(preview) ? preview.length : pulppoCount;
        } catch {
          // ignore parse errors, reachability is enough
        }
      }
    } catch (error) {
      console.log('Pulppo not reachable:', (error as Error).message);
    }

    const debugInfo = {
      timestamp: new Date().toISOString(),
      database_connection: lockWorks,
      staging_table: stagingExists,
      lock_status: lockStatus,
      pulppo_reachable: pulppoReachable,
      pulppo_estimated_count: pulppoCount,
      environment: {
        supabase_url: Deno.env.get('SUPABASE_URL') ? 'Set' : 'Missing',
        service_role_key: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ? 'Set' : 'Missing'
      }
    };

    const success = debugInfo.database_connection && debugInfo.staging_table && debugInfo.pulppo_reachable;
    
    console.log('✅ Debug completed:', { 
      success,
      db_ok: debugInfo.database_connection,
      staging_ok: debugInfo.staging_table,
      pulppo_ok: debugInfo.pulppo_reachable,
      lock_active: !!lockStatus
    });

    return new Response(
      JSON.stringify({ success, debug_info: debugInfo }),
      { status: 200, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );
  } catch (error) {
    console.error('❌ Debug failed:', error);
    return new Response(
      JSON.stringify({ 
        success: false, 
        error: (error as Error).message
      }),
      { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );
  }
});