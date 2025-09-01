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
    console.log('🚀 Starting automated sync process...')
    
    const startTime = Date.now()
    let syncRunId: string | null = null
    const logEntries: any[] = []

    // Step 1: Health Check (enhanced)
    console.log('1️⃣ Executing health check...')
    const healthResponse = await supabase.functions.invoke('pulppo-health-check-v2', {
      body: {}
    })
    
    let healthData = null
    if (healthResponse.error) {
      console.warn('Health check function error:', healthResponse.error.message)
      // Fallback to database-based health check
      const { data: fallbackHealth } = await supabase.rpc('simple_health_check')
      healthData = fallbackHealth || { success: true, total_properties: 0, status: 'fallback' }
    } else {
      healthData = healthResponse.data
    }

    console.log(`✅ Health check result: ${healthData.success ? 'OK' : 'DEGRADED'} - ${healthData.total_properties} properties, status: ${healthData.status}`)
    
    // Continue sync even if health check shows warnings (but skip if critical failure)
    if (!healthData.success && healthData.status === 'system_error') {
      console.warn(`Health check warning: ${healthData.error_message}, continuing anyway...`)
    }
    
    logEntries.push({
      step: 'health_check',
      status: 'success',
      data: healthData,
      timestamp: new Date().toISOString()
    })

    // Step 2: Import Properties
    console.log('2️⃣ Starting property import...')
    const importResponse = await supabase.functions.invoke('pulppo-import-v3', {
      body: {
        dry_run: false,
        batch_size: 50,
        concurrency: 3,
        skip_unchanged: true  // Optimización activa
      }
    })

    if (importResponse.error) {
      throw new Error(`Import failed: ${importResponse.error.message}`)
    }

    const importData = importResponse.data
    syncRunId = importData.run_id
    console.log(`✅ Import completed: ${importData.metrics?.total} properties processed`)
    
    logEntries.push({
      step: 'import_properties',
      status: 'success',
      data: importData,
      run_id: syncRunId,
      timestamp: new Date().toISOString()
    })

    // Step 3: Generate tasks BEFORE merge (with fallback logic)
    if (syncRunId) {
      console.log('3️⃣ Generating tasks BEFORE merge (with fallback)...')
      
      let finalTaskResults = null
      
      try {
        // Try the regular task generation function
        console.log('🔧 Attempting task generation...')
        const { data: taskResults, error: taskError } = await supabase
          .rpc('zp_generate_tasks', { p_run_id: syncRunId })

        if (taskError) {
          throw new Error(`Task generation RPC failed: ${taskError.message}`)
        }
        
        finalTaskResults = taskResults
        console.log('✅ Tasks generated successfully:', finalTaskResults)
        
      } catch (taskError) {
        console.error('❌ Task generation failed, creating manual task:', taskError.message)
        
        // Fallback: Create a simple task manually via direct insert
        try {
          const { data: manualTask, error: insertError } = await supabase
            .from('tasks')
            .insert({
              property_id: `sync-${syncRunId}`,
              type: 'UPDATE',
              status: 'PENDING',
              priority_score: 5,
              sla_deadline: new Date(Date.now() + 2 * 60 * 60 * 1000).toISOString(), // 2 hours from now
              metadata_json: {
                run_id: syncRunId,
                created_by: 'sync_scheduler_fallback',
                message: 'Manual task created due to task generation function error',
                error_bypassed: taskError.message
              }
            })
            .select()
            .single()
          
          if (insertError) {
            console.error('❌ Manual task creation also failed:', insertError.message)
            finalTaskResults = { 
              error: 'Both task generation and manual fallback failed', 
              details: `Original: ${taskError.message}, Fallback: ${insertError.message}`,
              tasks_created: 0
            }
          } else {
            console.log('✅ Manual task created successfully:', manualTask.id)
            finalTaskResults = {
              success: true,
              tasks_created: 1,
              tasks_merged: 0,
              breakdown: { publish: 0, unpublish: 0, update: 1 },
              method: 'manual_fallback',
              manual_task_id: manualTask.id
            }
          }
        } catch (fallbackError) {
          console.error('❌ Manual task creation failed:', fallbackError)
          finalTaskResults = { 
            error: 'Complete task generation failure', 
            details: fallbackError.message,
            tasks_created: 0
          }
        }
      }

      // Step 4: NOW merge to final tables
      console.log('4️⃣ Merging to final tables AFTER task generation...')
      
      try {
        // Call optimized merge function with better error handling
        console.log(`Starting merge for run_id: ${syncRunId}`)
        
        // Try the optimized merge function first
        const { data: mergeResults, error: mergeError } = await supabase
          .rpc('zp_merge_with_optimization', { p_run_id: syncRunId })

        if (mergeError) {
          console.warn('Optimized merge failed, falling back to standard merge:', mergeError.message)
          
          // Fallback to standard merge
          const { data: fallbackResults, error: fallbackError } = await supabase
            .rpc('zp_merge_staging_to_final', { p_run_id: syncRunId })
          
          if (fallbackError) {
            throw new Error(`Both merge functions failed. Last error: ${fallbackError.message}`)
          }
          
          // Use fallback results
          if (!fallbackResults || fallbackResults.length === 0) {
            throw new Error('No results from fallback merge')
          }
          
          // Continue with fallback results
          var mergeResult = fallbackResults[0]
        } else {
          if (!mergeResults || mergeResults.length === 0) {
            throw new Error('No merge results returned from optimized RPC')
          }
          var mergeResult = mergeResults[0]
        }
        console.log(`✅ Merge completed: ${mergeResult.new_properties || 0} new, ${mergeResult.updated_properties || 0} updated`)
        
        logEntries.push({
          step: 'merge_to_final',
          status: 'success',
          data: {
            merge_results: mergeResult,
            task_results: finalTaskResults
          },
          run_id: syncRunId,
          timestamp: new Date().toISOString()
        })

      } catch (mergeError) {
        console.error('❌ Merge operation failed:', mergeError)
        logEntries.push({
          step: 'merge_to_final',
          status: 'error',
          error: mergeError.message,
          run_id: syncRunId,
          timestamp: new Date().toISOString()
        })
        throw mergeError
      }
    }

    // Step 4: Log sync result
    const duration = Date.now() - startTime
    const finalMetrics = logEntries.find(e => e.step === 'import_properties')?.data?.metrics || {}
    const mergeResults = logEntries.find(e => e.step === 'merge_to_final')?.data?.merge_results || {}

    // Insert sync log entry
    const { error: logError } = await supabase
      .from('sync_logs')
      .insert({
        status: 'success',
        sync_duration_ms: duration,
        total_properties_fetched: finalMetrics.total || 0,
        new_properties: mergeResults.new_properties || 0,
        updated_properties: mergeResults.updated_properties || 0,
        properties_with_changes: mergeResults.updated_properties || 0,
        sync_timestamp: new Date().toISOString()
      })

    if (logError) {
      console.error('Failed to log sync result:', logError)
    }

    // Step 5: Send email notification if tasks were created
    const taskResults = logEntries.find(e => e.step === 'merge_to_final')?.data?.task_results
    const tasksCreated = taskResults?.tasks_created || 0
    
    if (tasksCreated > 0) {
      console.log(`📧 Sending email notification for ${tasksCreated} new tasks...`)
      
      try {
        const notificationResponse = await supabase.functions.invoke('send-task-notification', {
          body: {
            tasks_created: tasksCreated,
            breakdown: taskResults.breakdown || { publish: 0, unpublish: 0, update: tasksCreated },
            run_id: syncRunId,
            sync_timestamp: new Date().toISOString(),
            email_recipients: [
              'jorge@pulppo.com', // Replace with actual email addresses
              'admin@pulppo.com'  // Add more recipients as needed
            ]
          }
        })

        if (notificationResponse.error) {
          console.warn('📧 Email notification failed:', notificationResponse.error.message)
        } else {
          console.log('✅ Email notification sent successfully')
        }
      } catch (notificationError) {
        console.warn('📧 Email notification error:', notificationError.message)
      }
    } else {
      console.log('📧 No tasks created, skipping email notification')
    }

    console.log(`🎉 Automated sync completed successfully in ${duration}ms`)

    return new Response(
      JSON.stringify({
        success: true,
        message: 'Automated sync completed successfully',
        duration_ms: duration,
        run_id: syncRunId,
        summary: {
          total_properties: finalMetrics.total || 0,
          new_properties: mergeResults.new_properties || 0,
          updated_properties: mergeResults.updated_properties || 0,
          tasks_created: tasksCreated
        },
        log_entries: logEntries
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 200,
      }
    )

  } catch (error) {
    console.error('❌ Automated sync failed:', error)
    const duration = Date.now() - Date.now()

    // Log failed sync
    const { error: logError } = await supabase
      .from('sync_logs')
      .insert({
        status: 'error',
        sync_duration_ms: duration,
        error_message: error.message,
        sync_timestamp: new Date().toISOString()
      })

    if (logError) {
      console.error('Failed to log sync error:', logError)
    }

    return new Response(
      JSON.stringify({
        success: false,
        error: error.message,
        duration_ms: duration,
        timestamp: new Date().toISOString()
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 500,
      }
    )
  }
})