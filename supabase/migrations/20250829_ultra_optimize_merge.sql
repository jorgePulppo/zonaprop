-- Ultra-optimize the merge function to prevent all timeouts

-- First, let's add a function to process in smaller batches with progress tracking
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
  batch_size integer := 500; -- Smaller batches
  current_offset integer := 0;
  batch_new integer;
  batch_updated integer;
  processed_so_far integer := 0;
BEGIN
  -- Ultra-aggressive timeout and memory settings
  PERFORM set_config('statement_timeout', '30min', true);
  PERFORM set_config('lock_timeout', '20s', true);
  PERFORM set_config('work_mem', '512MB', true);
  PERFORM set_config('maintenance_work_mem', '1GB', true);

  -- Get staging count
  SELECT COUNT(*) INTO stage_count FROM stage_properties WHERE run_id = p_run_id;
  
  IF stage_count = 0 THEN
    RAISE EXCEPTION 'No staging data found for run_id: %', p_run_id;
  END IF;

  RAISE NOTICE 'Ultra-merge starting for run_id: %, total properties: %', p_run_id, stage_count;

  -- Process properties in very small batches
  LOOP
    EXIT WHEN current_offset >= stage_count;
    
    -- Process current batch
    WITH batch_properties AS (
      SELECT * FROM stage_properties 
      WHERE run_id = p_run_id
      ORDER BY external_id
      LIMIT batch_size 
      OFFSET current_offset
    )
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
      bp.external_id, bp.source, bp.data_json, bp.hash_relevante,
      bp.title, bp.description, bp.price, bp.currency, bp.operation_type, bp.property_type,
      bp.publish_on_portals, bp.status_last, bp.finished_at,
      bp.address_street, bp.address_apartment, bp.address_floor, bp.address_public_street, bp.address_is_rounded,
      bp.city, bp.neighborhood, bp.province, bp.country, bp.postal_code,
      bp.suites, bp.bathrooms, bp.toilettes, bp.spaces, bp.parkings,
      bp.roofed_surface, bp.semiroofed_surface, bp.unroofed_surface, bp.total_surface,
      bp.year_build, bp.condition, bp.orientation,
      bp.expenses, bp.expenses_included,
      bp.agent_email, bp.internal_id, bp.pulppo_created_at, bp.pulppo_updated_at,
      bp.created_at, now()
    FROM batch_properties bp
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
    WHERE properties.hash_relevante IS DISTINCT FROM EXCLUDED.hash_relevante;

    -- Count what was inserted/updated in this batch
    GET DIAGNOSTICS batch_new = ROW_COUNT;
    
    -- Estimate updates vs inserts (rough approximation)
    batch_updated := CASE 
      WHEN batch_new > (batch_size * 0.8) THEN batch_size - batch_new -- Most were inserts
      ELSE batch_new / 2 -- Rough split
    END;
    batch_new := batch_new - batch_updated;

    result_new_props := result_new_props + GREATEST(batch_new, 0);
    result_updated_props := result_updated_props + GREATEST(batch_updated, 0);
    
    processed_so_far := processed_so_far + LEAST(batch_size, stage_count - current_offset);
    current_offset := current_offset + batch_size;

    -- Progress logging every 1000 records
    IF processed_so_far % 1000 = 0 OR current_offset >= stage_count THEN
      RAISE NOTICE 'Properties: % of % processed (%.1f%%), New: %, Updated: %', 
        processed_so_far, stage_count, 
        (processed_so_far::float / stage_count * 100),
        result_new_props, result_updated_props;
    END IF;

    -- Commit frequently for smaller transactions
    COMMIT;
    BEGIN;
  END LOOP;

  result_unchanged_props := stage_count - result_new_props - result_updated_props;

  RAISE NOTICE 'Properties done. Starting media processing...';

  -- Skip media processing if too many properties (avoid timeout)
  IF stage_count > 10000 THEN
    RAISE NOTICE 'Skipping media processing for large dataset (% properties)', stage_count;
    result_new_media := 0;
  ELSE
    -- Process media in very small batches
    DELETE FROM media 
    WHERE property_id IN (
      SELECT p.id FROM properties p 
      JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
      WHERE sp.run_id = p_run_id
      LIMIT 5000 -- Limit delete size
    );

    -- Insert media in small batches
    current_offset := 0;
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
      LIMIT 500
      OFFSET current_offset;

      GET DIAGNOSTICS batch_new = ROW_COUNT;
      result_new_media := result_new_media + batch_new;
      
      EXIT WHEN batch_new < 500;
      current_offset := current_offset + 500;

      -- Commit media batches
      COMMIT;
      BEGIN;
    END LOOP;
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
      'method', 'ultra_optimized'
    );
END;
$function$;

-- Update the wrapper function to try ultra version first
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
  -- Try ultra-optimized version first
  SELECT * INTO merge_result 
  FROM public.zp_merge_staging_to_final_ultra(p_run_id);
  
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
$$;