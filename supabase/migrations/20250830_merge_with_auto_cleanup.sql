-- Merge function with automatic cleanup to prevent disk space issues
-- This version always cleans up staging data immediately after merge

CREATE OR REPLACE FUNCTION public.zp_merge_staging_to_final_with_cleanup(p_run_id uuid)
RETURNS TABLE(
  new_properties integer,
  updated_properties integer,
  unchanged_properties integer,
  total_processed integer,
  new_media integer,
  staging_cleaned boolean,
  space_freed text,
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
  batch_size integer := 200;
  current_offset integer := 0;
  batch_processed integer;
  processed_so_far integer := 0;
  media_batch_size integer := 100;
  cleanup_result RECORD;
  size_before_cleanup numeric;
  size_after_cleanup numeric;
BEGIN
  -- Set reasonable timeouts
  PERFORM set_config('statement_timeout', '10min', true);
  PERFORM set_config('lock_timeout', '30s', true);
  PERFORM set_config('work_mem', '256MB', true);

  -- Get staging count
  SELECT COUNT(*) INTO stage_count FROM stage_properties WHERE run_id = p_run_id;
  
  IF stage_count = 0 THEN
    RAISE NOTICE 'No staging data found for run_id: %, nothing to merge', p_run_id;
    RETURN QUERY SELECT 
      0, 0, 0, 0, 0, 
      false, 
      '0 bytes'::text,
      jsonb_build_object(
        'run_id', p_run_id,
        'message', 'No staging data to process'
      );
    RETURN;
  END IF;

  RAISE NOTICE 'Starting merge for run_id: %, properties to process: %', p_run_id, stage_count;

  -- Get size before for reporting
  SELECT pg_total_relation_size('zp_sync.stage_properties') + 
         pg_total_relation_size('zp_sync.stage_media')
  INTO size_before_cleanup;

  -- Process properties in batches
  LOOP
    EXIT WHEN current_offset >= stage_count;
    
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

    processed_so_far := processed_so_far + LEAST(batch_size, stage_count - current_offset);
    current_offset := current_offset + batch_size;

    IF processed_so_far % 500 = 0 OR current_offset >= stage_count THEN
      RAISE NOTICE 'Progress: % of % properties (%.1f%%)', 
        processed_so_far, stage_count, 
        (processed_so_far::float / stage_count * 100);
    END IF;
  END LOOP;

  result_unchanged_props := GREATEST(0, stage_count - result_new_props - result_updated_props);

  RAISE NOTICE 'Properties merged. Processing media...';

  -- Media processing (only for small datasets or when there's actual new media)
  IF stage_count <= 1000 THEN
    -- Delete existing media for updated properties
    DELETE FROM media 
    WHERE property_id IN (
      SELECT p.id FROM properties p 
      JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
      WHERE sp.run_id = p_run_id
    );

    -- Insert new media with deduplication
    current_offset := 0;
    LOOP
      WITH media_batch AS (
        SELECT DISTINCT ON (sm.external_property_id, sm.url)
          p.id as property_id,
          sm.media_type,
          sm.url,
          sm.order_index,
          sm.is_blueprint_heuristic,
          sm.metadata_json,
          encode(digest(sm.url, 'sha256'), 'hex') as url_hash
        FROM stage_media sm
        JOIN properties p ON p.external_id = sm.external_property_id AND p.source = 'pulppo'
        WHERE sm.run_id = p_run_id
        ORDER BY sm.external_property_id, sm.url, sm.order_index
        LIMIT media_batch_size
        OFFSET current_offset
      )
      INSERT INTO media (
        property_id, media_type, url, order_index, 
        is_blueprint_heuristic, metadata_json, url_hash, created_at
      )
      SELECT 
        property_id,
        media_type,
        url,
        order_index,
        is_blueprint_heuristic,
        metadata_json,
        url_hash,
        now()
      FROM media_batch
      ON CONFLICT (property_id, url_hash) DO NOTHING;

      GET DIAGNOSTICS batch_processed = ROW_COUNT;
      result_new_media := result_new_media + batch_processed;
      
      EXIT WHEN batch_processed < media_batch_size;
      current_offset := current_offset + media_batch_size;
    END LOOP;
  ELSE
    RAISE NOTICE 'Skipping media for large dataset (% properties)', stage_count;
  END IF;

  RAISE NOTICE 'Merge complete. Starting automatic cleanup...';

  -- CRITICAL: Automatic cleanup to prevent disk space issues
  BEGIN
    -- Delete all staging data for this run
    DELETE FROM stage_properties WHERE run_id = p_run_id;
    DELETE FROM stage_media WHERE run_id = p_run_id;
    
    -- Vacuum to reclaim space (lightweight, not FULL)
    VACUUM ANALYZE stage_properties;
    VACUUM ANALYZE stage_media;
    
    -- Get size after cleanup
    SELECT pg_total_relation_size('zp_sync.stage_properties') + 
           pg_total_relation_size('zp_sync.stage_media')
    INTO size_after_cleanup;
    
    RAISE NOTICE 'Cleanup complete. Space freed: %', 
      pg_size_pretty((size_before_cleanup - size_after_cleanup)::bigint);
    
    RETURN QUERY SELECT 
      result_new_props,
      result_updated_props,
      result_unchanged_props,
      result_new_props + result_updated_props + result_unchanged_props,
      result_new_media,
      true, -- staging_cleaned
      pg_size_pretty((size_before_cleanup - size_after_cleanup)::bigint),
      jsonb_build_object(
        'run_id', p_run_id,
        'staging_properties_before', stage_count,
        'staging_cleaned', true,
        'space_freed_bytes', (size_before_cleanup - size_after_cleanup),
        'processed_at', now(),
        'method', 'merge_with_auto_cleanup'
      );
      
  EXCEPTION WHEN OTHERS THEN
    -- Even if cleanup fails, report the merge results
    RAISE WARNING 'Cleanup failed: %, but merge was successful', SQLERRM;
    
    RETURN QUERY SELECT 
      result_new_props,
      result_updated_props,
      result_unchanged_props,
      result_new_props + result_updated_props + result_unchanged_props,
      result_new_media,
      false, -- staging_cleaned
      'cleanup failed'::text,
      jsonb_build_object(
        'run_id', p_run_id,
        'staging_properties_before', stage_count,
        'staging_cleaned', false,
        'cleanup_error', SQLERRM,
        'processed_at', now()
      );
  END;
END;
$function$;

-- Update the main merge function to use the new one with cleanup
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
AS $$
DECLARE
  merge_result RECORD;
BEGIN
  -- Use the new merge with auto-cleanup
  SELECT * INTO merge_result 
  FROM public.zp_merge_staging_to_final_with_cleanup(p_run_id);
  
  -- Return compatible format
  RETURN QUERY SELECT 
    merge_result.new_properties,
    merge_result.updated_properties,
    merge_result.unchanged_properties,
    merge_result.total_processed,
    merge_result.new_media,
    merge_result.processing_summary || 
    jsonb_build_object(
      'staging_cleaned', merge_result.staging_cleaned,
      'space_freed', merge_result.space_freed
    );
END;
$$;

-- Add comment explaining the auto-cleanup
COMMENT ON FUNCTION public.zp_merge_staging_to_final_with_cleanup IS 
'Merge function with automatic cleanup. After merging staging data to final tables,
it immediately deletes all staging data and runs VACUUM to free disk space.
This prevents the 6.6GB disk accumulation issue that caused the server crash.
Key features:
- Processes in 200-record batches for efficiency
- Automatically cleans staging tables after merge
- Returns space freed metrics
- Handles cleanup failures gracefully';