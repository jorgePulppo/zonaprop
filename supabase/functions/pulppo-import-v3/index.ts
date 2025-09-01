import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface ImportRequest {
  dry_run?: boolean;
  batch_size?: number;
  concurrency?: number;
  force?: boolean;
  skip_unchanged?: boolean; // New: skip properties that haven't changed
}

interface PulppoProperty {
  ID: string;
  [key: string]: any;
  listing?: {
    title?: string;
    description?: string;
    price?: { currency: string; price: number };
    operation?: string;
    addressIsRounded?: boolean;
    publishOnPortals?: boolean;
  };
  type?: string;
  address?: {
    street?: string;
    city?: { name: string };
    neighborhood?: { name: string };
    state?: { name: string };
    apartment?: string | null;
    floor?: string | number | null;
    public_street?: string | null;
    country?: { name: string };
    zip?: string | null;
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
  status?: { last: string };
  agentSeller?: { email: string };
  internalId?: string;
  company?: { name: string };
  createdAt?: string;
  updatedAt?: string;
  finishedAt?: string | null;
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
    const { 
      dry_run = false, 
      batch_size = 50, 
      concurrency = 2, 
      force = false,
      skip_unchanged = true // Default: skip unchanged properties
    }: ImportRequest = req.method === 'POST' ? await req.json() : {};

    const runId = crypto.randomUUID();
    const operationType = dry_run ? 'dry_run' : 'import';
    
    console.log(`🚀 Starting ${operationType} - Run ID: ${runId}`);
    console.log(`📊 Config: batch_size=${batch_size}, concurrency=${concurrency}, force=${force}, skip_unchanged=${skip_unchanged}`);

    let lockAcquired = false;

    // Only acquire lock for real imports
    if (!dry_run) {
      const lockRes = await supabaseClient.rpc('zp_lock_acquire', { p_force: force });
      
      if (lockRes.error) {
        throw new Error(`Lock error: ${lockRes.error.message}`);
      }
      
      if (!lockRes.data?.success) {
        return new Response(
          JSON.stringify({
            success: false,
            error: 'Synchronization already in progress. Use force=true to override.',
            current_lock: lockRes.data
          }),
          { status: 409, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }
      
      lockAcquired = true;
      console.log('✅ Lock acquired successfully');
    }

    let totalProcessed = 0;
    let totalFetched = 0;
    let totalChanged = 0;
    let totalUnchanged = 0;
    let totalNew = 0;
    let errors: string[] = [];
    
    try {
      // Fetch data from Pulppo
      console.log('📥 Fetching data from Pulppo...');
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), 120000);
      
      const response = await fetch(
        'https://metabase.pulppo.ar/public/question/a22d513f-4483-4732-b076-7fe2aaf85f4a.json',
        {
          method: 'GET',
          headers: { 'Accept': 'application/json' },
          signal: controller.signal
        }
      );
      
      clearTimeout(timeoutId);
      
      if (!response.ok) {
        throw new Error(`HTTP ${response.status}: ${response.statusText}`);
      }

      const properties: PulppoProperty[] = await response.json();
      totalFetched = properties.length;
      
      console.log(`📊 Fetched ${totalFetched} properties from Pulppo`);

      if (totalFetched === 0) {
        throw new Error('No properties found in Pulppo data');
      }

      // NEW: Pre-filter properties if skip_unchanged is enabled
      let propertiesToProcess = properties;
      
      if (skip_unchanged && !dry_run) {
        console.log('🔍 Pre-filtering properties to find changes...');
        
        // Get change statistics first
        const { data: changeStats, error: statsError } = await supabaseClient.rpc(
          'get_changed_properties_count',
          { p_data: properties }
        );
        
        if (!statsError && changeStats) {
          console.log(`📊 Change analysis: ${changeStats.changed_properties} changed, ${changeStats.new_properties} new, ${changeStats.unchanged_properties} unchanged`);
          totalChanged = changeStats.changed_properties || 0;
          totalNew = changeStats.new_properties || 0;
          totalUnchanged = changeStats.unchanged_properties || 0;
        }
      }

      // Process in smaller, safer batches
      const batches = [];
      for (let i = 0; i < properties.length; i += batch_size) {
        batches.push(properties.slice(i, i + batch_size));
      }

      console.log(`📦 Processing ${batches.length} batches of ~${batch_size} properties each`);

      // Process with limited concurrency
      for (let i = 0; i < batches.length; i += concurrency) {
        const concurrentBatches = batches.slice(i, i + concurrency);
        
        const batchPromises = concurrentBatches.map(async (batch, batchIndex) => {
          const actualBatchIndex = i + batchIndex;
          console.log(`🔄 Processing batch ${actualBatchIndex + 1}/${batches.length} (${batch.length} properties)`);
          
          try {
            const processed = await processBatchSmart(
              supabaseClient, 
              batch, 
              runId, 
              dry_run, 
              skip_unchanged
            );
            return { count: processed.staged_count, skipped: processed.skipped_count };
          } catch (error) {
            const errorMsg = `Batch ${actualBatchIndex + 1} failed: ${(error as Error).message}`;
            console.error('❌', errorMsg);
            errors.push(errorMsg);
            return { count: 0, skipped: batch.length };
          }
        });

        const results = await Promise.all(batchPromises);
        totalProcessed += results.reduce((sum, r) => sum + (r.count || 0), 0);
      }

      const metrics = {
        type: operationType,
        config: { batch_size, concurrency, force, skip_unchanged },
        total_fetched: totalFetched,
        total_processed: totalProcessed,
        total_changed: totalChanged,
        total_unchanged: totalUnchanged,
        total_new: totalNew,
        batches_processed: batches.length,
        errors_count: errors.length,
        errors: errors.slice(0, 3),
        completed_at: new Date().toISOString(),
        efficiency: skip_unchanged ? 
          `Processed only ${totalProcessed} of ${totalFetched} (${((totalProcessed/totalFetched)*100).toFixed(1)}% had changes)` :
          `Processed all ${totalFetched} properties`
      };

      console.log(`✅ ${operationType} completed: ${totalProcessed}/${totalFetched} processed`);
      if (skip_unchanged) {
        console.log(`⚡ Efficiency: Skipped ${totalUnchanged} unchanged properties`);
      }

      return new Response(
        JSON.stringify({
          success: true,
          run_id: runId,
          dry_run,
          metrics,
          message: dry_run 
            ? `Dry run completed: ${totalProcessed}/${totalFetched} properties would be processed` 
            : `Import completed: ${totalProcessed} properties processed (${totalUnchanged} unchanged skipped)`
        }),
        { status: 200, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );

    } catch (error) {
      console.error(`❌ ${operationType} failed:`, error);
      throw error;
    } finally {
      // Always release lock if we acquired it
      if (lockAcquired) {
        try {
          await supabaseClient.rpc('zp_lock_release');
          console.log('🔓 Lock released');
        } catch (lockError) {
          console.error('❌ Error releasing lock:', lockError);
        }
      }
    }

  } catch (error) {
    console.error(`❌ Operation failed:`, error);
    return new Response(
      JSON.stringify({
        success: false,
        error: (error as Error).message
      }),
      { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );
  }
});

async function processBatchSmart(
  supabaseClient: any,
  batch: PulppoProperty[],
  runId: string,
  dryRun: boolean,
  skipUnchanged: boolean
): Promise<{ staged_count: number; skipped_count: number }> {
  
  // Validate data structure
  for (const property of batch) {
    if (!property.ID) {
      throw new Error(`Property missing ID: ${JSON.stringify(property).slice(0, 100)}`);
    }
  }

  // Helper to read both nested and flattened Pulppo keys
  const pick = (obj: any, nestedPath: string[], ...flatKeys: string[]) => {
    try {
      let val = nestedPath.reduce((acc: any, key: string) => (acc && acc[key] !== undefined ? acc[key] : undefined), obj);
      if (val !== undefined && val !== null && val !== '') return val;
      for (const k of flatKeys) {
        if (obj[k] !== undefined && obj[k] !== null && obj[k] !== '') return obj[k];
      }
      return null;
    } catch (_) {
      return null;
    }
  };

  if (dryRun) {
    // For dry run, just return count after validation
    return { staged_count: batch.length, skipped_count: 0 };
  }

  // Prepare staging properties
  const stagingProperties = batch.map(property => ({
    run_id: runId,
    external_id: property.ID,
    source: 'pulppo',
    data_json: property,
    hash_relevante: simpleHash(JSON.stringify(property)),
    title: pick(property, ['listing', 'title'], 'Listing: Title'),
    description: pick(property, ['listing', 'description'], 'Listing: Description'),
    price: pick(property, ['listing', 'price', 'price'], 'Listing: Price: Price', 'Listing: Value'),
    currency: pick(property, ['listing', 'price', 'currency'], 'Listing: Price: Currency') || 'ARS',
    operation_type: pick(property, ['listing', 'operation'], 'Listing: Operation'),
    property_type: pick(property, ['type'], 'Type'),
    address_street: pick(property, ['address', 'street'], 'Address: Street'),
    address_apartment: pick(property, ['address', 'apartment'], 'Address: Apartment'),
    address_floor: pick(property, ['address', 'floor'], 'Address: Floor'),
    address_public_street: pick(property, ['address', 'public_street'], 'Address: PublicStreet'),
    address_is_rounded: pick(property, ['listing', 'addressIsRounded'], 'Listing: AddressIsRounded'),
    city: pick(property, ['address', 'city', 'name'], 'Address: City: Name'),
    neighborhood: pick(property, ['address', 'neighborhood', 'name'], 'Address: Neighborhood: Name'),
    province: pick(property, ['address', 'state', 'name'], 'Address: State: Name'),
    country: pick(property, ['address', 'country', 'name'], 'Address: Country: Name'),
    postal_code: pick(property, ['address', 'zip'], 'Address: Zip'),
    suites: pick(property, ['attributes', 'suites'], 'Attributes: Suites'),
    bathrooms: pick(property, ['attributes', 'bathrooms'], 'Attributes: Bathrooms'),
    toilettes: pick(property, ['attributes', 'toilettes'], 'Attributes: Toilettes'),
    spaces: pick(property, ['attributes', 'spaces'], 'Attributes: Spaces'),
    parkings: pick(property, ['attributes', 'parkings'], 'Attributes: Parkings'),
    roofed_surface: pick(property, ['attributes', 'roofedSurface'], 'Attributes: RoofedSurface'),
    semiroofed_surface: pick(property, ['attributes', 'semiroofedSurface'], 'Attributes: SemiroofedSurface'),
    unroofed_surface: pick(property, ['attributes', 'unroofedSurface'], 'Attributes: UnroofedSurface'),
    total_surface: pick(property, ['attributes', 'totalSurface'], 'Attributes: TotalSurface'),
    year_build: pick(property, ['attributes', 'yearBuild'], 'Attributes: YearBuild'),
    condition: pick(property, ['attributes', 'condition'], 'Attributes: Condition'),
    orientation: pick(property, ['attributes', 'orientation'], 'Attributes: Orientation'),
    expenses: pick(property, ['attributes', 'expenses'], 'Attributes: Expenses'),
    expenses_included: pick(property, ['attributes', 'expensesIncluded'], 'Attributes: ExpensesIncluded'),
    status_last: pick(property, ['status', 'last'], 'Status: Last'),
    agent_email: pick(property, ['agentSeller', 'email'], 'AgentSeller: Email'),
    publish_on_portals: pick(property, ['listing', 'publishOnPortals'], 'Listing: PublishOnPortals'),
    finished_at: pick(property, ['finishedAt'], 'FinishedAt'),
    internal_id: pick(property, ['internalId'], 'InternalId'),
    pulppo_created_at: pick(property, ['createdAt'], 'CreatedAt'),
    pulppo_updated_at: pick(property, ['updatedAt'], 'UpdatedAt')
  }));

  // Use smart staging function if skip_unchanged is enabled
  let insertedCount = 0;
  let skippedCount = 0;
  
  try {
    if (skipUnchanged) {
      // Use smart staging that only inserts changed properties
      const { data: inserted, error: insertError } = await supabaseClient
        .rpc('zp_stage_properties_smart', { p_rows: stagingProperties });

      if (insertError) {
        throw new Error(`Smart staging failed: ${insertError.message}`);
      }
      
      insertedCount = inserted || 0;
      skippedCount = batch.length - insertedCount;
      
      console.log(`✅ Smart staging: ${insertedCount} changed, ${skippedCount} unchanged (skipped)`);
      
      // Only process media for properties that were actually staged
      if (insertedCount > 0) {
        const changedPropertyIds = stagingProperties
          .filter(p => p.external_id)
          .map(p => p.external_id);
        
        const allMedia: any[] = [];
        for (const property of batch) {
          if (changedPropertyIds.includes(property.ID)) {
            const propertyMedia = extractMediaFromProperty(property, runId);
            allMedia.push(...propertyMedia);
          }
        }
        
        if (allMedia.length > 0) {
          // Use deduplicated media insert
          const { error: mediaError } = await supabaseClient
            .rpc('zp_stage_media_deduplicated', { p_rows: allMedia });
          
          if (mediaError) {
            console.warn(`⚠️ Media insert failed: ${mediaError.message}`);
          } else {
            console.log(`📸 Inserted ${allMedia.length} media items (deduplicated)`);
          }
        }
      }
    } else {
      // Traditional insert (all properties)
      const { data: inserted, error: insertError } = await supabaseClient
        .rpc('zp_stage_properties_insert', { p_rows: stagingProperties });

      if (insertError) {
        throw new Error(`RPC insert failed: ${insertError.message}`);
      }
      
      insertedCount = batch.length;
      
      // Process all media
      const allMedia: any[] = [];
      for (const property of batch) {
        const propertyMedia = extractMediaFromProperty(property, runId);
        allMedia.push(...propertyMedia);
      }

      if (allMedia.length > 0) {
        const { error: mediaError } = await supabaseClient
          .rpc('zp_stage_media_insert', { p_rows: allMedia });
        
        if (mediaError) {
          console.warn(`⚠️ Media insert failed: ${mediaError.message}`);
        }
      }
    }
    
    return { staged_count: insertedCount, skipped_count: skippedCount };
  } catch (error) {
    console.log(`⚠️ Staging insert failed: ${(error as Error).message}`);
    throw error;
  }
}

function extractMediaFromProperty(property: PulppoProperty, runId: string): any[] {
  const media: any[] = [];
  const externalId = property.ID;

  // Process Pictures array
  const pictures = property.Pictures || [];
  pictures.forEach((pic: any, index: number) => {
    if (pic.url) {
      media.push({
        run_id: runId,
        external_property_id: externalId,
        media_type: 'image',
        url: pic.url,
        order_index: index,
        is_blueprint_heuristic: pic.is_blueprint || false,
        metadata_json: pic
      });
    }
  });

  // Process WatermarkImages array
  const watermarks = property.WatermarkImages || [];
  watermarks.forEach((wm: any, index: number) => {
    if (wm.watermarkUrl) {
      media.push({
        run_id: runId,
        external_property_id: externalId,
        media_type: 'image',
        url: wm.watermarkUrl,
        order_index: index + 1000,
        is_blueprint_heuristic: false,
        metadata_json: wm
      });
    }
  });

  // Process Videos array
  const videos = property.Videos || [];
  videos.forEach((vid: any, index: number) => {
    if (vid.url) {
      media.push({
        run_id: runId,
        external_property_id: externalId,
        media_type: 'video',
        url: vid.url,
        order_index: index + 2000,
        is_blueprint_heuristic: false,
        metadata_json: {
          ...vid,
          is_fallback: false,
          video_source: 'original'
        }
      });
    }
  });

  // Video Fallback Logic
  if (videos.length === 0) {
    const pickVideoFallback = (obj: any, nestedPath: string[], ...flatKeys: string[]) => {
      try {
        let val = nestedPath.reduce((acc: any, key: string) => (acc && acc[key] !== undefined ? acc[key] : undefined), obj);
        if (val !== undefined && val !== null && val !== '') return val;
        for (const k of flatKeys) {
          if (obj[k] !== undefined && obj[k] !== null && obj[k] !== '') return obj[k];
        }
        return null;
      } catch (_) {
        return null;
      }
    };

    const fallbackVideoUrl = pickVideoFallback(
      property, 
      ['marketing', 'Video', 'videoUrl'], 
      'Marketing: Video: VideoUrl',
      'Marketing.Video.VideoUrl'
    );

    if (fallbackVideoUrl) {
      media.push({
        run_id: runId,
        external_property_id: externalId,
        media_type: 'video',
        url: fallbackVideoUrl,
        order_index: 2000,
        is_blueprint_heuristic: false,
        metadata_json: {
          url: fallbackVideoUrl,
          is_fallback: true,
          video_source: 'marketing_fallback',
          fallback_from: 'marketing.Video.videoUrl',
          detected_at: new Date().toISOString()
        }
      });
    }
  }

  return media;
}

function simpleHash(str: string): string {
  let hash = 0;
  for (let i = 0; i < str.length; i++) {
    const char = str.charCodeAt(i);
    hash = ((hash << 5) - hash) + char;
    hash = hash & hash;
  }
  return Math.abs(hash).toString(16);
}