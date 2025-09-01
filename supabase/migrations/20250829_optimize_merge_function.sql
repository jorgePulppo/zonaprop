-- Optimize merge function to prevent timeouts with batch processing and better indexes

-- Add missing indexes for better performance
CREATE INDEX IF NOT EXISTS idx_stage_properties_run_external ON zp_sync.stage_properties(run_id, external_id, source);
CREATE INDEX IF NOT EXISTS idx_stage_media_run_external ON zp_sync.stage_media(run_id, external_property_id);
CREATE INDEX IF NOT EXISTS idx_properties_external_source ON zp_sync.properties(external_id, source);
CREATE INDEX IF NOT EXISTS idx_media_property_batch ON zp_sync.media(property_id) INCLUDE (id);

-- Optimize the merge function with batch processing
CREATE OR REPLACE FUNCTION public.zp_merge_staging_to_final(p_run_id uuid)
RETURNS TABLE(
  new_properties integer,
  updated_properties integer,
  unchanged_properties integer,
  total_processed integer,
  new_media integer,
  processing_summary jsonb
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  result_new_props integer := 0;
  result_updated_props integer := 0;
  result_unchanged_props integer := 0;
  result_new_media integer := 0;
  stage_count integer;
  batch_size integer := 1000;
  current_offset integer := 0;
  batch_new integer;
  batch_updated integer;
  properties_to_update uuid[];
BEGIN
  -- Extend statement timeout for this transaction (20 minutes for large datasets)
  PERFORM set_config('statement_timeout', '20min', true);
  -- Reduce lock timeout to fail fast on deadlocks
  PERFORM set_config('lock_timeout', '30s', true);
  -- Increase work_mem for better sorting performance
  PERFORM set_config('work_mem', '256MB', true);

  -- Get staging count
  SELECT COUNT(*) INTO stage_count FROM stage_properties WHERE run_id = p_run_id;
  
  IF stage_count = 0 THEN
    RAISE EXCEPTION 'No staging data found for run_id: %', p_run_id;
  END IF;

  -- Log start
  RAISE NOTICE 'Starting merge for run_id: %, total staging properties: %', p_run_id, stage_count;

  -- Process properties in batches to avoid memory issues
  LOOP
    -- Process batch of properties
    WITH batch_data AS (
      SELECT * FROM stage_properties 
      WHERE run_id = p_run_id
      ORDER BY external_id  -- Consistent ordering for batching
      LIMIT batch_size 
      OFFSET current_offset
    ),
    upsert_result AS (
      INSERT INTO properties (
        external_id, source, data_json, hash_relevante,
        title, description, price, currency, operation_type, property_type,
        publish_on_portals, status_last, finished_at,
        address_street, address_apartment, address_floor, address_public_street, address_is_rounded,
        city, neighborhood, province, country, postal_code,
        suites, bathrooms, toilettes, spaces, parkings,
        roofed_surface, semiroofed_surface, unroofed_surface, total_surface,
        year_build, condition, orientation,
        expenses, expenses_included,
        agent_email, internal_id, pulppo_created_at, pulppo_updated_at,
        created_at, updated_at
      )
      SELECT 
        bd.external_id, bd.source, bd.data_json, bd.hash_relevante,
        bd.title, bd.description, bd.price, bd.currency, bd.operation_type, bd.property_type,
        bd.publish_on_portals, bd.status_last, bd.finished_at,
        bd.address_street, bd.address_apartment, bd.address_floor, bd.address_public_street, bd.address_is_rounded,
        bd.city, bd.neighborhood, bd.province, bd.country, bd.postal_code,
        bd.suites, bd.bathrooms, bd.toilettes, bd.spaces, bd.parkings,
        bd.roofed_surface, bd.semiroofed_surface, bd.unroofed_surface, bd.total_surface,
        bd.year_build, bd.condition, bd.orientation,
        bd.expenses, bd.expenses_included,
        bd.agent_email, bd.internal_id, bd.pulppo_created_at, bd.pulppo_updated_at,
        bd.created_at, now()
      FROM batch_data bd
      ON CONFLICT (external_id, source) DO UPDATE SET
        data_json = EXCLUDED.data_json,
        hash_relevante = EXCLUDED.hash_relevante,
        title = EXCLUDED.title,
        description = EXCLUDED.description,
        price = EXCLUDED.price,
        currency = EXCLUDED.currency,
        operation_type = EXCLUDED.operation_type,
        property_type = EXCLUDED.property_type,
        publish_on_portals = EXCLUDED.publish_on_portals,
        status_last = EXCLUDED.status_last,
        finished_at = EXCLUDED.finished_at,
        address_street = EXCLUDED.address_street,
        address_apartment = EXCLUDED.address_apartment,
        address_floor = EXCLUDED.address_floor,
        address_public_street = EXCLUDED.address_public_street,
        address_is_rounded = EXCLUDED.address_is_rounded,
        city = EXCLUDED.city,
        neighborhood = EXCLUDED.neighborhood,
        province = EXCLUDED.province,
        country = EXCLUDED.country,
        postal_code = EXCLUDED.postal_code,
        suites = EXCLUDED.suites,
        bathrooms = EXCLUDED.bathrooms,
        toilettes = EXCLUDED.toilettes,
        spaces = EXCLUDED.spaces,
        parkings = EXCLUDED.parkings,
        roofed_surface = EXCLUDED.roofed_surface,
        semiroofed_surface = EXCLUDED.semiroofed_surface,
        unroofed_surface = EXCLUDED.unroofed_surface,
        total_surface = EXCLUDED.total_surface,
        year_build = EXCLUDED.year_build,
        condition = EXCLUDED.condition,
        orientation = EXCLUDED.orientation,
        expenses = EXCLUDED.expenses,
        expenses_included = EXCLUDED.expenses_included,
        agent_email = EXCLUDED.agent_email,
        internal_id = EXCLUDED.internal_id,
        pulppo_created_at = EXCLUDED.pulppo_created_at,
        pulppo_updated_at = EXCLUDED.pulppo_updated_at,
        updated_at = now()
      WHERE properties.hash_relevante IS DISTINCT FROM EXCLUDED.hash_relevante
      RETURNING 
        CASE WHEN xmax = 0 THEN 'INSERT' ELSE 'UPDATE' END as operation
    )
    SELECT 
      COUNT(*) FILTER (WHERE operation = 'INSERT'),
      COUNT(*) FILTER (WHERE operation = 'UPDATE')
    INTO batch_new, batch_updated
    FROM upsert_result;

    -- Accumulate results
    result_new_props := result_new_props + COALESCE(batch_new, 0);
    result_updated_props := result_updated_props + COALESCE(batch_updated, 0);

    -- Exit when no more records
    EXIT WHEN current_offset >= stage_count;
    
    current_offset := current_offset + batch_size;
    
    -- Log progress every 5000 records
    IF current_offset % 5000 = 0 THEN
      RAISE NOTICE 'Processed % of % properties', LEAST(current_offset, stage_count), stage_count;
    END IF;
  END LOOP;

  -- Calculate unchanged
  result_unchanged_props := stage_count - result_new_props - result_updated_props;

  RAISE NOTICE 'Properties processed. New: %, Updated: %, Unchanged: %', 
    result_new_props, result_updated_props, result_unchanged_props;

  -- Collect property IDs that need media updates (do this once)
  SELECT ARRAY_AGG(p.id) INTO properties_to_update
  FROM properties p 
  JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
  WHERE sp.run_id = p_run_id;

  IF array_length(properties_to_update, 1) > 0 THEN
    -- Delete existing media in batches
    RAISE NOTICE 'Deleting existing media for % properties', array_length(properties_to_update, 1);
    
    -- Use batched delete to avoid long locks
    FOR i IN 0..CEIL(array_length(properties_to_update, 1)::float / 1000) - 1 LOOP
      DELETE FROM media 
      WHERE property_id = ANY(properties_to_update[i * 1000 + 1:LEAST((i + 1) * 1000, array_length(properties_to_update, 1))]);
    END LOOP;

    -- Insert new media in batches
    RAISE NOTICE 'Inserting new media';
    
    current_offset := 0;
    LOOP
      WITH batch_media AS (
        SELECT 
          p.id as property_id,
          sm.media_type,
          sm.url,
          sm.order_index,
          sm.is_blueprint_heuristic,
          sm.metadata_json
        FROM stage_media sm
        JOIN properties p ON p.external_id = sm.external_property_id AND p.source = 'pulppo'
        WHERE sm.run_id = p_run_id
        ORDER BY sm.external_property_id, sm.order_index
        LIMIT batch_size
        OFFSET current_offset
      )
      INSERT INTO media (
        property_id, media_type, url, order_index, 
        is_blueprint_heuristic, metadata_json, created_at
      )
      SELECT 
        property_id,
        media_type,
        url,
        order_index,
        is_blueprint_heuristic,
        metadata_json,
        now()
      FROM batch_media;

      GET DIAGNOSTICS batch_new = ROW_COUNT;
      result_new_media := result_new_media + batch_new;
      
      EXIT WHEN batch_new < batch_size;
      current_offset := current_offset + batch_size;
      
      -- Log progress
      IF current_offset % 5000 = 0 THEN
        RAISE NOTICE 'Inserted % media records', result_new_media;
      END IF;
    END LOOP;
  END IF;

  RAISE NOTICE 'Merge completed. Total media inserted: %', result_new_media;

  -- Return results
  RETURN QUERY SELECT 
    result_new_props,
    result_updated_props,
    result_unchanged_props,
    result_new_props + result_updated_props + result_unchanged_props,
    result_new_media,
    jsonb_build_object(
      'run_id', p_run_id,
      'staging_properties', stage_count,
      'processed_at', now(),
      'final_table_status', 'updated',
      'batch_size', batch_size
    );
END;
$function$;

-- Add function to analyze and vacuum tables after large merges
CREATE OR REPLACE FUNCTION public.zp_optimize_tables()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
BEGIN
  -- Analyze tables for better query planning
  ANALYZE properties;
  ANALYZE media;
  ANALYZE stage_properties;
  ANALYZE stage_media;
  
  -- Note: VACUUM cannot be run inside a transaction block
  -- It should be run separately by a maintenance job
END;
$function$;

-- Create a helper function to run merge with optimization
CREATE OR REPLACE FUNCTION public.zp_merge_with_optimization(p_run_id uuid)
RETURNS TABLE(
  new_properties integer,
  updated_properties integer,
  unchanged_properties integer,
  total_processed integer,
  new_media integer,
  processing_summary jsonb
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  merge_result RECORD;
BEGIN
  -- Run the merge
  SELECT * INTO merge_result 
  FROM public.zp_merge_staging_to_final(p_run_id);
  
  -- Optimize tables after merge
  PERFORM public.zp_optimize_tables();
  
  -- Return the merge results
  RETURN QUERY SELECT 
    merge_result.new_properties,
    merge_result.updated_properties,
    merge_result.unchanged_properties,
    merge_result.total_processed,
    merge_result.new_media,
    merge_result.processing_summary;
END;
$function$;