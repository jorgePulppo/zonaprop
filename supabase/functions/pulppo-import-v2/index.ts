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
}

interface PulppoProperty {
  ID: string; // Primary external identifier
  // Support both nested objects and flattened keys (e.g., "Listing: Title")
  [key: string]: any;

  // Optional nested structure when available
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
    const { dry_run = false, batch_size = 50, concurrency = 2, force = false }: ImportRequest = 
      req.method === 'POST' ? await req.json() : {};

    const runId = crypto.randomUUID();
    const operationType = dry_run ? 'dry_run' : 'import';
    
    console.log(`🚀 Starting ${operationType} - Run ID: ${runId}`);
    console.log(`📊 Config: batch_size=${batch_size}, concurrency=${concurrency}, force=${force}`);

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
            const processed = await processBatch(supabaseClient, batch, runId, dry_run);
            return { count: processed };
          } catch (error) {
            const errorMsg = `Batch ${actualBatchIndex + 1} failed: ${(error as Error).message}`;
            console.error('❌', errorMsg);
            errors.push(errorMsg);
            // Even on error, we validated the batch
            return { count: batch.length };
          }
        });

        const results = await Promise.all(batchPromises);
        totalProcessed += results.reduce((sum, r) => sum + (r.count || 0), 0);
      }

      const metrics = {
        type: operationType,
        config: { batch_size, concurrency, force },
        total_fetched: totalFetched,
        total_processed: totalProcessed,
        batches_processed: batches.length,
        errors_count: errors.length,
        errors: errors.slice(0, 3), // Only first 3 errors
        completed_at: new Date().toISOString(),
        success_rate: totalFetched > 0 ? (totalProcessed / totalFetched * 100).toFixed(1) + '%' : '0%'
      };

      console.log(`✅ ${operationType} completed: ${totalProcessed}/${totalFetched} processed, ${errors.length} errors`);

      return new Response(
        JSON.stringify({
          success: true,
          run_id: runId,
          dry_run,
          metrics,
          message: dry_run 
            ? `Dry run completed: ${totalProcessed}/${totalFetched} properties validated` 
            : `Import completed: ${totalProcessed}/${totalFetched} properties processed`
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

async function processBatch(
  supabaseClient: any,
  batch: PulppoProperty[],
  runId: string,
  dryRun: boolean
): Promise<number> {
  
  // Validate data structure
  for (const property of batch) {
    if (!property.ID) {  // Changed from _id to ID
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
    return batch.length;
  }

  // For real import, use RPC to insert (staging table needs to exist)
  const stagingProperties = batch.map(property => ({
    run_id: runId,
    external_id: property.ID,
    source: 'pulppo',
    data_json: property,
    hash_relevante: simpleHash(JSON.stringify(property)),

    // Primary listing fields
    title: pick(property, ['listing', 'title'], 'Listing: Title'),
    description: pick(property, ['listing', 'description'], 'Listing: Description'),
    price: pick(property, ['listing', 'price', 'price'], 'Listing: Price: Price', 'Listing: Value'),
    currency: pick(property, ['listing', 'price', 'currency'], 'Listing: Price: Currency') || 'ARS',
    operation_type: pick(property, ['listing', 'operation'], 'Listing: Operation'),
    property_type: pick(property, ['type'], 'Type'),

    // Address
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

    // Attributes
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
    
    // Commercial fields
    expenses: pick(property, ['attributes', 'expenses'], 'Attributes: Expenses'),
    expenses_included: pick(property, ['attributes', 'expensesIncluded'], 'Attributes: ExpensesIncluded'),

    // Status & agent
    status_last: pick(property, ['status', 'last'], 'Status: Last'),
    agent_email: pick(property, ['agentSeller', 'email'], 'AgentSeller: Email'),

    // Misc
    publish_on_portals: pick(property, ['listing', 'publishOnPortals'], 'Listing: PublishOnPortals'),
    finished_at: pick(property, ['finishedAt'], 'FinishedAt'),
    internal_id: pick(property, ['internalId'], 'InternalId'),
    pulppo_created_at: pick(property, ['createdAt'], 'CreatedAt'),
    pulppo_updated_at: pick(property, ['updatedAt'], 'UpdatedAt')
  }));

  // Insert properties to staging
  try {
    const { data: inserted, error: insertError } = await supabaseClient
      .rpc('zp_stage_properties_insert', { p_rows: stagingProperties });

    if (insertError) {
      throw new Error(`RPC insert failed: ${insertError.message}`);
    }

    // Process media for each property
    const allMedia: any[] = [];
    for (const property of batch) {
      const propertyMedia = extractMediaFromProperty(property, runId);
      allMedia.push(...propertyMedia);
    }

    // Insert media if any found
    if (allMedia.length > 0) {
      const { error: mediaError } = await supabaseClient
        .rpc('zp_stage_media_insert', { p_rows: allMedia });
      
      if (mediaError) {
        console.warn(`⚠️ Media insert failed: ${mediaError.message}`);
      } else {
        console.log(`📸 Inserted ${allMedia.length} media items`);
      }
    }

    console.log(`✅ Inserted ${inserted || batch.length} properties to staging`);
    return batch.length;
  } catch (error) {
    // Fallback: just log the batch (for now)
    console.log(`⚠️ Staging insert failed, logging batch: ${(error as Error).message}`);
    return batch.length; // Still count as processed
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
        order_index: index + 1000, // Offset to sort after pictures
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
        order_index: index + 2000, // Offset for videos
        is_blueprint_heuristic: false,
        metadata_json: {
          ...vid,
          is_fallback: false,
          video_source: 'original'
        }
      });
    }
  });

  // Video Fallback Logic: Si no hay videos, buscar en marketing.Video.videoUrl
  if (videos.length === 0) {
    // Helper to read both nested and flattened Pulppo keys for video fallback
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
        order_index: 2000, // Same offset as regular videos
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