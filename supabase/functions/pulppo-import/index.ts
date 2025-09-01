import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface ImportRequest {
  dry_run?: boolean;
  batch_size?: number;
  concurrency?: number;
}

interface PulppoProperty {
  _id: string;
  company?: { name: string };
  internalId?: string;
  agentSeller?: { email: string };
  status?: { last: string };
  listing?: {
    publishOnPortals: boolean;
    addressIsRounded?: boolean;
    operation?: string;
    title?: string;
    description?: string;
    price?: { currency: string; price: number };
  };
  type?: string;
  address?: {
    street?: string;
    apartment?: string;
    floor?: string;
    publicStreet?: string;
    city?: { name: string };
    neighborhood?: { name: string };
    state?: { name: string };
    country?: { name: string };
    zip?: string;
  };
  attributes?: {
    suites?: number;
    bathrooms?: number;
    toilettes?: number;
    spaces?: number;
    parkings?: number;
    roofedSurface?: number;
    semiroofedSurface?: number;
    unroofedSurface?: number;
    totalSurface?: number;
    yearBuild?: number;
    condition?: string;
    orientation?: string;
  };
  watermarkImages?: Array<{ url: string }>;
  videos?: Array<{ url: string }>;
  virtualTour?: string;
  pictures?: Array<{ url: string; blueprint?: boolean }>;
  createdAt?: string;
  updatedAt?: string;
  finishedAt?: string;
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
    const { dry_run = false, batch_size = 400, concurrency = 4 }: ImportRequest = 
      req.method === 'POST' ? await req.json() : {};

    const runId = crypto.randomUUID();
    
    console.log(`🚀 Starting Pulppo import - Run ID: ${runId}`);
    console.log(`📊 Config: dry_run=${dry_run}, batch_size=${batch_size}, concurrency=${concurrency}`);

    // 1. Acquire lock
    const lockResult = await supabaseClient.functions.invoke('sync-lock', {
      body: { action: 'acquire', locked_by: `import-${runId}` }
    });

    if (!lockResult.data?.success) {
      return new Response(
        JSON.stringify({
          success: false,
          error: 'Synchronization already in progress',
          current_lock: lockResult.data?.current_lock
        }),
        { status: 409, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );
    }

    // 2. Log start of sync run
    const { data: syncRun, error: syncRunError } = await supabaseClient
      .from('zp_sync.sync_runs')
      .insert({
        id: runId,
        status: 'RUNNING',
        dry_run,
        metrics_json: { 
          type: 'full_import', 
          config: { batch_size, concurrency },
          started_at: new Date().toISOString()
        }
      })
      .select()
      .single();

    if (syncRunError) {
      console.error('❌ Error creating sync run:', syncRunError);
      throw syncRunError;
    }

    let totalProcessed = 0;
    let errors: string[] = [];
    
    try {
      // 3. Fetch data from Pulppo with streaming to handle large JSON
      console.log('📥 Fetching data from Pulppo...');
      const pulppoUrl = 'https://metabase.pulppo.ar/public/question/a22d513f-4483-4732-b076-7fe2aaf85f4a.json';
      
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort('timeout'), 120000); // 2min timeout
      
      const response = await fetch(pulppoUrl, {
        method: 'GET',
        headers: { 'Accept': 'application/json' },
        signal: controller.signal
      });
      
      clearTimeout(timeoutId);
      
      if (!response.ok) {
        throw new Error(`HTTP ${response.status}: ${response.statusText}`);
      }

      const properties: PulppoProperty[] = await response.json();
      console.log(`📊 Fetched ${properties.length} properties from Pulppo`);

      if (properties.length === 0) {
        throw new Error('No properties found in Pulppo data');
      }

      // 4. Process in batches with concurrency control
      const batches = [];
      for (let i = 0; i < properties.length; i += batch_size) {
        batches.push(properties.slice(i, i + batch_size));
      }

      console.log(`📦 Processing ${batches.length} batches of ~${batch_size} properties each`);

      // Process batches with concurrency limit
      for (let i = 0; i < batches.length; i += concurrency) {
        const concurrentBatches = batches.slice(i, i + concurrency);
        
        const batchPromises = concurrentBatches.map(async (batch, batchIndex) => {
          const actualBatchIndex = i + batchIndex;
          console.log(`🔄 Processing batch ${actualBatchIndex + 1}/${batches.length} (${batch.length} properties)`);
          
          try {
            await processBatch(supabaseClient, batch, runId, dry_run);
            totalProcessed += batch.length;
            return { success: true, count: batch.length };
          } catch (error) {
            const errorMsg = `Batch ${actualBatchIndex + 1} failed: ${(error as Error).message}`;
            console.error('❌', errorMsg);
            errors.push(errorMsg);
            return { success: false, error: errorMsg };
          }
        });

        await Promise.all(batchPromises);
      }

      // 5. Merge staging to final tables (only if not dry run)
      let finalMetrics = { new_properties: 0, updated_properties: 0, unchanged_properties: 0 };
      
      if (!dry_run) {
        console.log('🔄 Merging staging data to final tables...');
        const { data: mergeResult, error: mergeError } = await supabaseClient
          .rpc('zp_merge_staging_to_final', { p_run_id: runId });

        if (mergeError) {
          throw new Error(`Merge failed: ${mergeError.message}`);
        }

        if (mergeResult && mergeResult.length > 0) {
          const result = mergeResult[0];
          finalMetrics = {
            new_properties: result.new_properties || 0,
            updated_properties: result.updated_properties || 0,
            unchanged_properties: result.unchanged_properties || 0
          };
        }
      }

      // 6. Update sync run as completed
      const finalStatus = errors.length > 0 ? 'COMPLETED' : 'COMPLETED'; // Even with errors, mark as completed if we processed some
      const metrics = {
        type: 'full_import',
        config: { batch_size, concurrency },
        total_fetched: properties.length,
        total_processed: totalProcessed,
        batches_processed: batches.length,
        errors_count: errors.length,
        errors: errors.slice(0, 5), // Only store first 5 errors
        ...finalMetrics,
        completed_at: new Date().toISOString()
      };

      await supabaseClient
        .from('zp_sync.sync_runs')
        .update({
          status: finalStatus,
          ended_at: new Date().toISOString(),
          total_processed: totalProcessed,
          metrics_json: metrics,
          error_message: errors.length > 0 ? errors.join('; ') : null
        })
        .eq('id', runId);

      console.log(`✅ Import completed: ${totalProcessed} processed, ${errors.length} errors`);

      return new Response(
        JSON.stringify({
          success: true,
          run_id: runId,
          dry_run,
          metrics,
          message: dry_run 
            ? `Dry run completed: ${totalProcessed} properties would be processed` 
            : `Import completed: ${finalMetrics.new_properties} new, ${finalMetrics.updated_properties} updated, ${finalMetrics.unchanged_properties} unchanged`
        }),
        {
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } catch (error) {
      // Update sync run as failed
      await supabaseClient
        .from('zp_sync.sync_runs')
        .update({
          status: 'FAILED',
          ended_at: new Date().toISOString(),
          total_processed: totalProcessed,
          error_message: (error as Error).message,
          metrics_json: {
            type: 'full_import',
            config: { batch_size, concurrency },
            total_processed: totalProcessed,
            errors: [error.message],
            failed_at: new Date().toISOString()
          }
        })
        .eq('id', runId);

      throw error;
    } finally {
      // Always release lock
      try {
        await supabaseClient.functions.invoke('sync-lock', {
          body: { action: 'release' }
        });
      } catch (lockError) {
        console.error('❌ Error releasing lock:', lockError);
      }
    }

  } catch (error) {
    console.error('❌ Import failed:', error);
    return new Response(
      JSON.stringify({
        success: false,
        error: (error as Error).message
      }),
      {
        status: 500,
        headers: { 'Content-Type': 'application/json', ...corsHeaders }
      }
    );
  }
});

async function processBatch(
  supabaseClient: any,
  batch: PulppoProperty[],
  runId: string,
  dryRun: boolean
): Promise<void> {
  
  if (dryRun) {
    // For dry run, just validate data structure
    for (const property of batch) {
      if (!property._id) {
        throw new Error(`Property missing _id: ${JSON.stringify(property).slice(0, 100)}`);
      }
    }
    return;
  }

  // Normalize properties and insert into staging
  const stagingProperties = batch.map(property => ({
    run_id: runId,
    external_id: property._id,
    source: 'pulppo',
    data_json: property,
    hash_relevante: null, // Will be calculated by trigger or in merge function
    
    // Normalized fields
    title: property.listing?.title || null,
    description: property.listing?.description || null,
    price: property.listing?.price?.price || null,
    currency: property.listing?.price?.currency || 'ARS',
    operation_type: property.listing?.operation || null,
    property_type: property.type || null,
    publish_on_portals: property.listing?.publishOnPortals ?? false,
    status_last: property.status?.last || null,
    finished_at: property.finishedAt ? new Date(property.finishedAt).toISOString() : null,
    
    address_street: property.address?.street || null,
    address_apartment: property.address?.apartment || null,
    address_floor: property.address?.floor || null,
    address_public_street: property.address?.publicStreet || null,
    address_is_rounded: property.listing?.addressIsRounded ?? false,
    city: property.address?.city?.name || null,
    neighborhood: property.address?.neighborhood?.name || null,
    province: property.address?.state?.name || null,
    country: property.address?.country?.name || 'Argentina',
    postal_code: property.address?.zip || null,
    
    suites: property.attributes?.suites || null,
    bathrooms: property.attributes?.bathrooms || null,
    toilettes: property.attributes?.toilettes || null,
    spaces: property.attributes?.spaces || null,
    parkings: property.attributes?.parkings || null,
    roofed_surface: property.attributes?.roofedSurface || null,
    semiroofed_surface: property.attributes?.semiroofedSurface || null,
    unroofed_surface: property.attributes?.unroofedSurface || null,
    total_surface: property.attributes?.totalSurface || null,
    year_build: property.attributes?.yearBuild || null,
    condition: property.attributes?.condition || null,
    orientation: property.attributes?.orientation || null,
    
    agent_email: property.agentSeller?.email || null,
    internal_id: property.internalId || null,
    pulppo_created_at: property.createdAt ? new Date(property.createdAt).toISOString() : null,
    pulppo_updated_at: property.updatedAt ? new Date(property.updatedAt).toISOString() : null
  }));

  // Calculate hash for each property
  for (const stagingProperty of stagingProperties) {
    const { data: hashResult, error: hashError } = await supabaseClient
      .rpc('zp_calculate_property_hash', { 
        property_data: stagingProperty.data_json 
      });
    
    if (hashError) {
      console.warn(`⚠️ Error calculating hash for ${stagingProperty.external_id}:`, hashError);
    } else {
      stagingProperty.hash_relevante = hashResult || null;
    }
  }

  // Insert into staging table
  const { error: insertError } = await supabaseClient
    .from('zp_sync.stage_properties')
    .insert(stagingProperties);

  if (insertError) {
    throw new Error(`Failed to insert batch into staging: ${insertError.message}`);
  }
}