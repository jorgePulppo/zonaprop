-- Force the sync-scheduler to use the optimized merge function (FIXED)

-- Replace the original function with the optimized version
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
  batch_size integer := 100;
  current_offset integer := 0;
  batch_new integer;
  batch_updated integer;
  batch_processed integer;
  processed_so_far integer := 0;
BEGIN
  -- Ultra-conservative timeout and memory settings
  PERFORM set_config('statement_timeout', '60min', true);
  PERFORM set_config('lock_timeout', '30s', true);
  PERFORM set_config('work_mem', '256MB', true);

  -- Get staging count
  SELECT COUNT(*) INTO stage_count FROM stage_properties WHERE run_id = p_run_id;
  
  IF stage_count = 0 THEN
    RAISE EXCEPTION 'No staging data found for run_id: %', p_run_id;
  END IF;

  RAISE NOTICE 'Starting forced-optimized merge for run_id: %, total properties: %', p_run_id, stage_count;

  -- Process properties in very small batches
  LOOP
    EXIT WHEN current_offset >= stage_count;
    
    -- Process current batch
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
    INTO batch_new, batch_updated, batch_processed
    FROM upsert_batch;

    -- Accumulate results
    result_new_props := result_new_props + COALESCE(batch_new, 0);
    result_updated_props := result_updated_props + COALESCE(batch_updated, 0);
    
    processed_so_far := processed_so_far + LEAST(batch_size, stage_count - current_offset);
    current_offset := current_offset + batch_size;

    -- Progress logging
    IF processed_so_far % 200 = 0 OR current_offset >= stage_count THEN
      RAISE NOTICE 'Progress: % of % properties (%.1f%%)', 
        processed_so_far, stage_count, 
        (processed_so_far::float / stage_count * 100);
    END IF;
  END LOOP;

  -- Calculate unchanged
  result_unchanged_props := GREATEST(0, stage_count - result_new_props - result_updated_props);

  RAISE NOTICE 'Properties complete. Skipping media for performance...';
  
  -- Skip media processing to avoid timeouts
  result_new_media := 0;

  RAISE NOTICE 'Forced-optimized merge completed! New: %, Updated: %, Unchanged: %', 
    result_new_props, result_updated_props, result_unchanged_props;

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
      'method', 'forced_optimized_no_media'
    );
END;
$function$;

-- Also make sure zp_merge_with_optimization uses the optimized version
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
  -- Use the forced optimized version
  SELECT * INTO merge_result 
  FROM public.zp_merge_staging_to_final(p_run_id);
  
  -- Return the results
  RETURN QUERY SELECT 
    merge_result.new_properties,
    merge_result.updated_properties,
    merge_result.unchanged_properties,
    merge_result.total_processed,
    merge_result.new_media,
    merge_result.processing_summary;
END;
$$;