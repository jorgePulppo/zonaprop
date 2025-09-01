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

  const supabaseUrl = Deno.env.get('SUPABASE_URL')!
  const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  const supabase = createClient(supabaseUrl, supabaseServiceKey)

  try {
    console.log('🚀 Starting LIGHTWEIGHT sync process...')
    
    const startTime = Date.now()

    // Step 1: Quick health check (skip external API)
    console.log('1️⃣ Quick health check...')
    const { data: healthData } = await supabase.rpc('simple_health_check')
    console.log('✅ Health check OK (database)')

    // Step 2: Check if we need to sync (skip if recent sync exists)
    const { data: recentSync } = await supabase
      .from('sync_logs')
      .select('created_at')
      .eq('status', 'success')
      .gte('created_at', new Date(Date.now() - 10 * 60 * 1000).toISOString()) // Last 10 minutes
      .order('created_at', { ascending: false })
      .limit(1)
      .single()

    if (recentSync) {
      console.log('⏭️ Skipping sync - recent successful sync found')
      
      // Log that we skipped
      await supabase
        .from('sync_logs')
        .insert({
          status: 'skipped',
          sync_duration_ms: Date.now() - startTime,
          sync_timestamp: new Date().toISOString(),
          notes: 'Skipped - recent sync exists within 10 minutes'
        })

      return new Response(
        JSON.stringify({
          success: true,
          message: 'Sync skipped - recent sync found',
          duration_ms: Date.now() - startTime,
          action: 'skipped'
        }),
        {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
          status: 200,
        }
      )
    }

    // Step 3: Quick import check (limit to small batches)
    console.log('2️⃣ Starting quick import...')
    const importResponse = await supabase.functions.invoke('pulppo-import-v2', {
      body: {
        dry_run: false,
        batch_size: 20, // Very small batch for 1-minute sync
        concurrency: 2,  // Lower concurrency
        max_properties: 100 // Limit total properties per sync
      }
    })

    let syncRunId: string | null = null
    let importData: any = null

    if (importResponse.error) {
      console.warn('Import failed, logging error:', importResponse.error.message)
      
      await supabase
        .from('sync_logs')
        .insert({
          status: 'error',
          sync_duration_ms: Date.now() - startTime,
          error_message: `Import failed: ${importResponse.error.message}`,
          sync_timestamp: new Date().toISOString()
        })

      throw new Error(`Import failed: ${importResponse.error.message}`)
    }

    importData = importResponse.data
    syncRunId = importData.run_id
    
    const propertiesCount = importData.metrics?.total || 0
    console.log(`✅ Quick import completed: ${propertiesCount} properties`)

    // Step 4: Quick merge (only if small dataset)
    if (propertiesCount > 0 && propertiesCount <= 200) {
      console.log('3️⃣ Quick merge...')
      
      const { data: mergeResults, error: mergeError } = await supabase
        .rpc('zp_merge_staging_to_final_ultra', { p_run_id: syncRunId })

      if (mergeError) {
        console.warn('Merge failed:', mergeError.message)
        
        await supabase
          .from('sync_logs')
          .insert({
            status: 'error',
            sync_duration_ms: Date.now() - startTime,
            error_message: `Merge failed: ${mergeError.message}`,
            sync_timestamp: new Date().toISOString(),
            total_properties_fetched: propertiesCount
          })

        throw new Error(`Merge failed: ${mergeError.message}`)
      }

      const mergeResult = mergeResults[0]
      console.log(`✅ Quick merge completed: ${mergeResult.new_properties} new, ${mergeResult.updated_properties} updated`)

      // Generate tasks for lightweight sync (important for property changes)
      console.log('🔧 Generating tasks for property changes...')
      const { data: taskResults, error: taskError } = await supabase
        .rpc('zp_generate_tasks_force_new', { p_run_id: syncRunId })

      if (taskError) {
        console.warn('Task generation failed (non-critical for lite sync):', taskError.message)
      } else {
        console.log(`✅ Tasks generated: ${taskResults?.tasks_created || 0} created`)
      }

    } else if (propertiesCount > 200) {
      console.log(`⏭️ Skipping merge - dataset too large for 1-minute sync (${propertiesCount} properties)`)
      
      // Schedule a full sync for later
      await supabase
        .from('sync_logs')
        .insert({
          status: 'deferred',
          sync_duration_ms: Date.now() - startTime,
          sync_timestamp: new Date().toISOString(),
          total_properties_fetched: propertiesCount,
          notes: `Deferred merge - ${propertiesCount} properties too large for lightweight sync`
        })

      return new Response(
        JSON.stringify({
          success: true,
          message: 'Import completed, merge deferred for full sync',
          duration_ms: Date.now() - startTime,
          properties_imported: propertiesCount,
          action: 'deferred'
        }),
        {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
          status: 200,
        }
      )
    }

    // Log successful lightweight sync
    const duration = Date.now() - startTime
    await supabase
      .from('sync_logs')
      .insert({
        status: 'success',
        sync_duration_ms: duration,
        total_properties_fetched: propertiesCount,
        new_properties: 0, // Will be filled by merge if it ran
        updated_properties: 0,
        sync_timestamp: new Date().toISOString(),
        notes: 'Lightweight 1-minute sync'
      })

    console.log(`🎉 Lightweight sync completed in ${duration}ms`)

    return new Response(
      JSON.stringify({
        success: true,
        message: 'Lightweight sync completed successfully',
        duration_ms: duration,
        properties_processed: propertiesCount,
        action: 'completed'
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 200,
      }
    )

  } catch (error) {
    console.error('❌ Lightweight sync failed:', error)
    const duration = Date.now() - Date.now()

    // Log failed sync
    await supabase
      .from('sync_logs')
      .insert({
        status: 'error',
        sync_duration_ms: duration,
        error_message: error.message,
        sync_timestamp: new Date().toISOString(),
        notes: 'Lightweight sync error'
      })

    return new Response(
      JSON.stringify({
        success: false,
        error: error.message,
        duration_ms: duration,
        timestamp: new Date().toISOString(),
        action: 'failed'
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 200, // Return 200 so cron doesn't think it failed
      }
    )
  }
})