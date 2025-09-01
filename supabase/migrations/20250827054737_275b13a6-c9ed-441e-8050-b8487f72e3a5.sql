-- Drop existing function to allow signature change
DROP FUNCTION IF EXISTS public.zp_merge_staging_to_final(uuid);

-- Create RPC for inserting media to staging
CREATE OR REPLACE FUNCTION public.zp_stage_media_insert(p_rows jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  inserted integer := 0;
BEGIN
  IF p_rows IS NULL OR jsonb_array_length(p_rows) = 0 THEN
    RETURN 0;
  END IF;

  INSERT INTO stage_media (
    run_id, external_property_id, media_type, url, 
    order_index, is_blueprint_heuristic, metadata_json
  )
  SELECT
    (r->>'run_id')::uuid,
    r->>'external_property_id',
    r->>'media_type',
    r->>'url',
    COALESCE((r->>'order_index')::int, 0),
    COALESCE((r->>'is_blueprint_heuristic')::boolean, false),
    (r->'metadata_json')::jsonb
  FROM jsonb_array_elements(p_rows) AS r;

  GET DIAGNOSTICS inserted = ROW_COUNT;
  RETURN inserted;
END;
$$;

-- Create new merge function with updated signature  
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
AS $$
DECLARE
  result_new_props integer := 0;
  result_updated_props integer := 0;
  result_unchanged_props integer := 0;
  result_new_media integer := 0;
  stage_count integer;
BEGIN
  -- Get staging count
  SELECT COUNT(*) INTO stage_count FROM stage_properties WHERE run_id = p_run_id;
  
  IF stage_count = 0 THEN
    RAISE EXCEPTION 'No staging data found for run_id: %', p_run_id;
  END IF;

  -- Insert/Update properties using UPSERT
  WITH upsert_result AS (
    INSERT INTO properties (
      external_id, source, data_json, hash_relevante,
      title, description, price, currency, operation_type, property_type,
      publish_on_portals, status_last, finished_at,
      address_street, address_apartment, address_floor, address_public_street, address_is_rounded,
      city, neighborhood, province, country, postal_code,
      suites, bathrooms, toilettes, spaces, parkings,
      roofed_surface, semiroofed_surface, unroofed_surface, total_surface,
      year_build, condition, orientation,
      agent_email, internal_id, pulppo_created_at, pulppo_updated_at,
      created_at, updated_at
    )
    SELECT 
      sp.external_id, sp.source, sp.data_json, sp.hash_relevante,
      sp.title, sp.description, sp.price, sp.currency, sp.operation_type, sp.property_type,
      sp.publish_on_portals, sp.status_last, sp.finished_at,
      sp.address_street, sp.address_apartment, sp.address_floor, sp.address_public_street, sp.address_is_rounded,
      sp.city, sp.neighborhood, sp.province, sp.country, sp.postal_code,
      sp.suites, sp.bathrooms, sp.toilettes, sp.spaces, sp.parkings,
      sp.roofed_surface, sp.semiroofed_surface, sp.unroofed_surface, sp.total_surface,
      sp.year_build, sp.condition, sp.orientation,
      sp.agent_email, sp.internal_id, sp.pulppo_created_at, sp.pulppo_updated_at,
      sp.created_at, now()
    FROM stage_properties sp
    WHERE sp.run_id = p_run_id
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
  INTO result_new_props, result_updated_props
  FROM upsert_result;

  -- Calculate unchanged (total staging - new - updated)
  result_unchanged_props := stage_count - result_new_props - result_updated_props;

  -- Process media (delete existing and insert new)
  DELETE FROM media 
  WHERE property_id IN (
    SELECT p.id FROM properties p 
    JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
    WHERE sp.run_id = p_run_id
  );

  -- Insert new media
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
  WHERE sm.run_id = p_run_id;
  
  GET DIAGNOSTICS result_new_media = ROW_COUNT;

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
      'final_table_status', 'updated'
    );
END;
$$;