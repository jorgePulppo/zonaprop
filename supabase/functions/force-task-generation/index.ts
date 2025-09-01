import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface ForceTaskRequest {
  run_id: string;
  task_type?: 'PUBLISH' | 'UPDATE' | 'UNPUBLISH';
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
    const { run_id, task_type = 'PUBLISH' }: ForceTaskRequest = 
      req.method === 'POST' ? await req.json() : {};

    if (!run_id) {
      return new Response(
        JSON.stringify({ success: false, error: 'run_id is required' }),
        { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );
    }

    console.log(`🔧 Force generating ${task_type} tasks for run_id: ${run_id}`);

    // Get all properties created in the last hour (since it's the first import)
    const { data: recentProperties, error: recentError } = await supabaseClient
      .from('zp_sync.properties')
      .select('id, external_id, title, city, operation_type, property_type, publish_on_portals')
      .gte('created_at', '2025-08-28T05:25:00Z') // After the import started
      .order('created_at', { ascending: false });

    if (recentError) {
      throw new Error(`Error fetching properties: ${recentError.message}`);
    }

    console.log(`📍 Found ${recentProperties?.length || 0} recent properties to process`);
    
    if (!recentProperties || recentProperties.length === 0) {
      return new Response(
        JSON.stringify({ 
          success: false, 
          error: 'No properties found for the given run_id or recent timeframe' 
        }),
        { status: 404, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );
    }

    // Create tasks for each property
    const tasksToCreate = recentProperties.map((property) => ({
      property_id: property.id,
      type: task_type,
      status: 'PENDING',
      priority_score: 5, // Medium priority
      sla_deadline: new Date(Date.now() + (task_type === 'PUBLISH' ? 4 * 60 * 60 * 1000 : 2 * 60 * 60 * 1000)), // 4h for PUBLISH, 2h for others
      metadata_json: {
        run_id: run_id,
        force_generated: true,
        generation_reason: 'Manual force generation for first import',
        property_external_id: property.external_id,
        property_title: property.title,
        city: property.city,
        operation_type: property.operation_type,
        property_type: property.property_type,
        publish_on_portals: property.publish_on_portals
      }
    }));

    console.log(`📋 Creating ${tasksToCreate.length} ${task_type} tasks...`);

    // Insert tasks in batches to avoid timeout
    const batchSize = 100;
    let totalCreated = 0;

    for (let i = 0; i < tasksToCreate.length; i += batchSize) {
      const batch = tasksToCreate.slice(i, i + batchSize);
      
      const { error: insertError } = await supabaseClient
        .from('zp_sync.tasks')
        .insert(batch);

      if (insertError) {
        console.error(`Error inserting batch ${i / batchSize + 1}:`, insertError);
        throw new Error(`Error creating tasks: ${insertError.message}`);
      }

      totalCreated += batch.length;
      console.log(`✅ Created batch ${i / batchSize + 1}: ${batch.length} tasks (total: ${totalCreated})`);
    }

    return new Response(
      JSON.stringify({
        success: true,
        run_id,
        tasks_created: totalCreated,
        task_type,
        message: `Force generated ${totalCreated} ${task_type} tasks for run ${run_id}`,
        properties_processed: recentProperties.length
      }),
      { status: 200, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );

  } catch (error) {
    console.error(`❌ Force task generation failed:`, error);
    return new Response(
      JSON.stringify({
        success: false,
        error: (error as Error).message
      }),
      { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );
  }
});