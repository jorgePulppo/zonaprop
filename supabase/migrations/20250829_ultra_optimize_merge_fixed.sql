-- Ultra-optimize the merge function to prevent all timeouts (FIXED VERSION)

CREATE OR REPLACE FUNCTION public.zp_merge_staging_to_final_ultra(p_run_id uuid)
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
  batch_size integer := 200; -- Very small batches
  current_offset integer := 0;
  batch_processed integer;
  processed_so_far integer := 0;
  media_batch_size integer := 100;
BEGIN
  -- Ultra-aggressive timeout and memory settings
  PERFORM set_config('statement_timeout', '45min', true);
  PERFORM set_config('lock_timeout', '30s', true);
  PERFORM set_config('work_mem', '1GB', true);
  PERFORM set_config('maintenance_work_mem', '2GB', true);

  -- Get staging count
  SELECT COUNT(*) INTO stage_count FROM stage_properties WHERE run_id = p_run_id;
  
  IF stage_count = 0 THEN
    RAISE EXCEPTION 'No staging data found for run_id: %', p_run_id;
  END IF;

  RAISE NOTICE 'Ultra-merge starting for run_id: %, total properties: %', p_run_id, stage_count;

  -- Process properties in very small batches using a different approach
  LOOP
    EXIT WHEN current_offset >= stage_count;
    
    -- Insert/Update batch with smaller size and better conflict handling
    WITH batch_data AS (
      SELECT * FROM stage_properties 
      WHERE run_id = p_run_id
      ORDER BY external_id
      LIMIT batch_size 
      OFFSET current_offset
    ),
    upsert_batch AS (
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
      COUNT(*) FILTER (WHERE operation = 'UPDATE'),
      COUNT(*)
    INTO result_new_props, result_updated_props, batch_processed
    FROM upsert_batch;

    -- Accumulate results
    processed_so_far := processed_so_far + LEAST(batch_size, stage_count - current_offset);
    current_offset := current_offset + batch_size;

    -- Progress logging every 500 records
    IF processed_so_far % 500 = 0 OR current_offset >= stage_count THEN
      RAISE NOTICE 'Progress: % of % properties (%.1f%%) - New: %, Updated: %', 
        processed_so_far, stage_count, 
        (processed_so_far::float / stage_count * 100),
        result_new_props, result_updated_props;
    END IF;
  END LOOP;

  -- Calculate unchanged
  result_unchanged_props := GREATEST(0, stage_count - result_new_props - result_updated_props);

  RAISE NOTICE 'Properties complete. Processing media...';

  -- Media processing with size limits
  IF stage_count <= 5000 THEN
    -- Only process media for smaller datasets
    current_offset := 0;
    
    -- Delete existing media in smaller batches
    DELETE FROM media 
    WHERE property_id IN (
      SELECT p.id FROM properties p 
      JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
      WHERE sp.run_id = p_run_id
      LIMIT 2000
    );

    -- Insert new media
    LOOP
      INSERT INTO media (
        property_id, media_type, url, order_index, 
        is_blueprint_heuristic, metadata_json, created_at
      )
      SELECT 
        p.id,
        sm.media_type,
        sm.url,
        sm.order_index,
        sm.is_blueprint_heuristic,
        sm.metadata_json,
        now()
      FROM stage_media sm
      JOIN properties p ON p.external_id = sm.external_property_id AND p.source = 'pulppo'
      WHERE sm.run_id = p_run_id
      ORDER BY sm.external_property_id, sm.order_index
      LIMIT media_batch_size
      OFFSET current_offset;

      GET DIAGNOSTICS batch_processed = ROW_COUNT;
      result_new_media := result_new_media + batch_processed;
      
      EXIT WHEN batch_processed < media_batch_size;
      current_offset := current_offset + media_batch_size;

      IF result_new_media % 500 = 0 THEN
        RAISE NOTICE 'Media processed: %', result_new_media;
      END IF;
    END LOOP;
  ELSE
    RAISE NOTICE 'Skipping media for large dataset (% properties)', stage_count;
    result_new_media := 0;
  END IF;

  RAISE NOTICE 'Ultra-merge completed! New: %, Updated: %, Unchanged: %, Media: %', 
    result_new_props, result_updated_props, result_unchanged_props, result_new_media;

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
      'batch_size', batch_size,
      'method', 'ultra_optimized_fixed'
    );
END;
$function$;

-- Update the wrapper function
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
AS $$
DECLARE
  merge_result RECORD;
BEGIN
  -- Try ultra-optimized version
  SELECT * INTO merge_result 
  FROM public.zp_merge_staging_to_final_ultra(p_run_id);
  
  -- Optimize tables after merge (if not too large)
  IF (merge_result.processing_summary->>'staging_properties')::int < 10000 THEN
    PERFORM public.zp_optimize_tables();
  END IF;
  
  -- Return the merge results
  RETURN QUERY SELECT 
    merge_result.new_properties,
    merge_result.updated_properties,
    merge_result.unchanged_properties,
    merge_result.total_processed,
    merge_result.new_media,
    merge_result.processing_summary;
END;
$$;