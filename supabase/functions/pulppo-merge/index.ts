import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface MergeRequest {
  run_id: string;
  force?: boolean;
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
    const { run_id, force = false }: MergeRequest = 
      req.method === 'POST' ? await req.json() : {};

    if (!run_id) {
      return new Response(
        JSON.stringify({ success: false, error: 'run_id is required' }),
        { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );
    }

    console.log(`🔄 Starting merge for run_id: ${run_id}, force: ${force}`);

    // Check if lock is needed for merge operations
    if (!force) {
      const lockRes = await supabaseClient.rpc('zp_lock_acquire', { p_force: false });
      
      if (lockRes.error) {
        throw new Error(`Lock error: ${lockRes.error.message}`);
      }
      
      if (!lockRes.data?.success) {
        return new Response(
          JSON.stringify({
            success: false,
            error: 'System is locked by another operation. Use force=true to override.',
            current_lock: lockRes.data
          }),
          { status: 409, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }
      console.log('✅ Merge lock acquired');
    }

    let lockAcquired = !force;

    try {
      // Execute merge operation
      const { data: mergeResult, error: mergeError } = await supabaseClient
        .rpc('zp_merge_staging_to_final', { p_run_id: run_id });

      if (mergeError) {
        throw new Error(`Merge failed: ${mergeError.message}`);
      }

      if (!mergeResult || mergeResult.length === 0) {
        throw new Error('No merge results returned');
      }

      const result = mergeResult[0];
      
      console.log(`✅ Merge completed:`, {
        new_properties: result.new_properties,
        updated_properties: result.updated_properties, 
        unchanged_properties: result.unchanged_properties,
        total_processed: result.total_processed,
        new_media: result.new_media
      });

      // Generate tasks based on property changes (Fase 2)
      console.log(`🔧 Generating tasks for run ${run_id}...`);
      let taskResults = null;
      
      try {
        const { data: tasksResult, error: tasksError } = await supabaseClient
          .rpc('zp_generate_tasks', { p_run_id: run_id });

        if (tasksError) {
          console.error('❌ Tasks generation error:', tasksError);
          taskResults = { error: 'Task generation failed', details: tasksError.message };
        } else {
          taskResults = tasksResult;
          console.log('✅ Tasks generation completed:', tasksResult);
        }
      } catch (taskError) {
        console.error('❌ Tasks generation exception:', taskError);
        taskResults = { error: 'Task generation failed', details: (taskError as Error).message };
      }

      return new Response(
        JSON.stringify({
          success: true,
          run_id,
          merge_results: {
            new_properties: result.new_properties,
            updated_properties: result.updated_properties,
            unchanged_properties: result.unchanged_properties,
            total_processed: result.total_processed,
            new_media: result.new_media,
            processing_summary: result.processing_summary
          },
          task_results: taskResults,
          message: `Merge and task generation completed: ${result.new_properties} new, ${result.updated_properties} updated, ${result.unchanged_properties} unchanged (${result.new_media} media items). Tasks: ${taskResults?.tasks_created || 0} created, ${taskResults?.tasks_merged || 0} merged.`
        }),
        { status: 200, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );

    } finally {
      // Always release lock if we acquired it
      if (lockAcquired) {
        try {
          await supabaseClient.rpc('zp_lock_release');
          console.log('🔓 Merge lock released');
        } catch (lockError) {
          console.error('❌ Error releasing merge lock:', lockError);
        }
      }
    }

  } catch (error) {
    console.error(`❌ Merge operation failed:`, error);
    return new Response(
      JSON.stringify({
        success: false,
        error: (error as Error).message
      }),
      { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );
  }
});