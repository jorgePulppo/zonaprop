import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req) => {
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );

    console.log('Starting enhanced Pulppo health check...');

    const pulppoUrl = 'https://metabase.pulppo.ar/public/question/a22d513f-4483-4732-b076-7fe2aaf85f4a.json';

    let healthResult = {
      success: false,
      status: 'unknown',
      total_properties: 0,
      fetch_duration_ms: 0,
      error_message: null as string | null,
      pulppo_reachable: false,
      method: 'external_api',
      timestamp: new Date().toISOString()
    };

    // Try to reach Pulppo API with timeout
    try {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort('timeout'), 10000); // 10 second timeout

      const start = Date.now();
      const response = await fetch(pulppoUrl, {
        method: 'HEAD', // Just check if endpoint is reachable
        signal: controller.signal,
        headers: {
          'Accept': 'application/json',
          'User-Agent': 'Supabase-Edge-Function'
        }
      });
      
      clearTimeout(timeoutId);
      healthResult.fetch_duration_ms = Date.now() - start;
      healthResult.pulppo_reachable = response.ok;
      healthResult.status = response.ok ? 'api_reachable' : 'api_error';
      
      if (response.ok) {
        // If we can reach the API, estimate property count from recent syncs
        const { data: recentSync } = await supabaseClient
          .from('sync_logs')
          .select('total_properties_fetched')
          .eq('status', 'success')
          .gt('total_properties_fetched', 0)
          .order('created_at', { ascending: false })
          .limit(1)
          .single();
        
        healthResult.total_properties = recentSync?.total_properties_fetched || 1000; // fallback estimate
        healthResult.success = true;
        healthResult.status = 'healthy';
      }
      
    } catch (error) {
      console.log('Pulppo API unreachable:', error);
      healthResult.error_message = `API unreachable: ${error.message}`;
      healthResult.status = 'api_unreachable';
      
      // Fallback: If API is unreachable, check if we have recent data
      const { data: recentSync } = await supabaseClient
        .from('sync_logs')
        .select('total_properties_fetched, created_at')
        .eq('status', 'success')
        .gt('total_properties_fetched', 0)
        .order('created_at', { ascending: false })
        .limit(1)
        .single();
      
      if (recentSync) {
        const lastSyncDate = new Date(recentSync.created_at);
        const hoursSinceLastSync = (Date.now() - lastSyncDate.getTime()) / (1000 * 60 * 60);
        
        if (hoursSinceLastSync < 24) { // Data is less than 24 hours old
          healthResult.success = true;
          healthResult.status = 'cached_data_available';
          healthResult.total_properties = recentSync.total_properties_fetched;
          healthResult.method = 'recent_cache';
        } else {
          healthResult.status = 'stale_data';
          healthResult.total_properties = recentSync.total_properties_fetched;
        }
      }
    }

    // Always return 200 OK for the scheduler to continue
    // The scheduler will check the 'success' field to determine if sync should continue
    console.log('Health check result:', healthResult);

    return new Response(
      JSON.stringify(healthResult),
      { 
        status: 200, // Always return 200 so scheduler doesn't fail
        headers: { 
          'Content-Type': 'application/json', 
          ...corsHeaders 
        } 
      }
    );

  } catch (error) {
    console.error('❌ Health check failed:', error);

    // Even on error, return 200 with failure details
    const errorResult = {
      success: false,
      status: 'system_error',
      total_properties: 0,
      error_message: error.message,
      timestamp: new Date().toISOString()
    };

    return new Response(
      JSON.stringify(errorResult),
      {
        status: 200, // Return 200 even on error
        headers: {
          'Content-Type': 'application/json',
          ...corsHeaders,
        },
      }
    );
  }
});