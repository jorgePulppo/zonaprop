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
    console.log('🔄 Auto-sync trigger starting...');

    // First, check if a sync is already running
    const { data: recentSyncs, error: checkError } = await supabaseClient
      .from('sync_logs')
      .select('sync_timestamp, status')
      .order('sync_timestamp', { ascending: false })
      .limit(1);

    if (checkError) {
      console.error('Error checking recent syncs:', checkError);
    }

    const lastSync = recentSyncs?.[0];
    const now = new Date();
    const lastSyncTime = lastSync ? new Date(lastSync.sync_timestamp) : null;
    const minutesSinceLastSync = lastSyncTime ? 
      (now.getTime() - lastSyncTime.getTime()) / (1000 * 60) : Infinity;

    console.log(`Last sync was ${minutesSinceLastSync.toFixed(1)} minutes ago`);

    // If last sync was less than 45 seconds ago, skip to avoid overlaps
    if (minutesSinceLastSync < 0.75) {
      console.log('⏳ Skipping - sync too recent');
      return new Response(JSON.stringify({
        success: true,
        message: 'Sync skipped - too recent',
        minutes_since_last: minutesSinceLastSync
      }), {
        headers: { 'Content-Type': 'application/json', ...corsHeaders }
      });
    }

    // Trigger the actual sync
    console.log('🚀 Triggering sync-scheduler...');
    const syncResponse = await fetch(`${Deno.env.get('SUPABASE_URL')}/functions/v1/sync-scheduler`, {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({ action: 'full_sync', triggered_by: 'auto_sync_trigger' })
    });

    const syncResult = await syncResponse.json();
    console.log('✅ Sync triggered successfully:', syncResult.success);

    // Schedule the next trigger in 60 seconds using a different approach
    // We'll use a simple HTTP request that we fire-and-forget
    setTimeout(async () => {
      try {
        console.log('⏰ Scheduling next auto-sync trigger...');
        await fetch(`${Deno.env.get('SUPABASE_URL')}/functions/v1/auto-sync-trigger`, {
          method: 'POST',
          headers: {
            'Authorization': `Bearer ${Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')}`,
            'Content-Type': 'application/json'
          },
          body: JSON.stringify({ auto_chain: true })
        });
      } catch (error) {
        console.error('Failed to schedule next trigger:', error);
      }
    }, 60000); // 60 seconds

    return new Response(JSON.stringify({
      success: true,
      message: 'Auto-sync trigger completed',
      sync_result: syncResult,
      next_trigger_in: '60 seconds'
    }), {
      headers: { 'Content-Type': 'application/json', ...corsHeaders }
    });

  } catch (error) {
    console.error('❌ Auto-sync trigger failed:', error);
    return new Response(JSON.stringify({
      success: false,
      error: (error as Error).message
    }), {
      status: 500,
      headers: { 'Content-Type': 'application/json', ...corsHeaders }
    });
  }
});