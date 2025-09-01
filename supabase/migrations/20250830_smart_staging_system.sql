-- Smart Staging System: Only stage properties that actually changed
-- This prevents the 6.6 GB disk space issue by filtering BEFORE inserting

-- Function to insert only changed properties into staging
CREATE OR REPLACE FUNCTION zp_sync.zp_stage_properties_smart(p_rows jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  inserted_count integer := 0;
  prop_record jsonb;
  existing_hash text;
BEGIN
  -- Process each property one by one to check if it changed
  FOR prop_record IN SELECT * FROM jsonb_array_elements(p_rows)
  LOOP
    -- Get existing hash for this property
    SELECT hash_relevante INTO existing_hash
    FROM zp_sync.properties
    WHERE external_id = (prop_record->>'external_id')::text
      AND source = COALESCE((prop_record->>'source')::text, 'pulppo')
    LIMIT 1;
    
    -- Only insert if hash is different or property doesn't exist
    IF existing_hash IS NULL OR existing_hash != (prop_record->>'hash_relevante')::text THEN
      INSERT INTO zp_sync.stage_properties (
        run_id, external_id, source, data_json, hash_relevante,
        title, description, price, currency, operation_type, property_type,
        address_street, address_apartment, address_floor, address_public_street, address_is_rounded,
        city, neighborhood, province, country, postal_code,
        suites, bathrooms, toilettes, spaces, parkings,
        roofed_surface, semiroofed_surface, unroofed_surface, total_surface,
        year_build, condition, orientation,
        expenses, expenses_included,
        status_last, agent_email,
        publish_on_portals, finished_at, internal_id,
        pulppo_created_at, pulppo_updated_at,
        created_at
      ) VALUES (
        (prop_record->>'run_id')::uuid,
        (prop_record->>'external_id')::text,
        COALESCE((prop_record->>'source')::text, 'pulppo'),
        (prop_record->'data_json')::jsonb,
        (prop_record->>'hash_relevante')::text,
        (prop_record->>'title')::text,
        (prop_record->>'description')::text,
        (prop_record->>'price')::numeric,
        (prop_record->>'currency')::text,
        (prop_record->>'operation_type')::text,
        (prop_record->>'property_type')::text,
        (prop_record->>'address_street')::text,
        (prop_record->>'address_apartment')::text,
        (prop_record->>'address_floor')::text,
        (prop_record->>'address_public_street')::text,
        (prop_record->>'address_is_rounded')::boolean,
        (prop_record->>'city')::text,
        (prop_record->>'neighborhood')::text,
        (prop_record->>'province')::text,
        (prop_record->>'country')::text,
        (prop_record->>'postal_code')::text,
        (prop_record->>'suites')::integer,
        (prop_record->>'bathrooms')::integer,
        (prop_record->>'toilettes')::integer,
        (prop_record->>'spaces')::integer,
        (prop_record->>'parkings')::integer,
        (prop_record->>'roofed_surface')::numeric,
        (prop_record->>'semiroofed_surface')::numeric,
        (prop_record->>'unroofed_surface')::numeric,
        (prop_record->>'total_surface')::numeric,
        (prop_record->>'year_build')::integer,
        (prop_record->>'condition')::text,
        (prop_record->>'orientation')::text,
        (prop_record->>'expenses')::numeric,
        (prop_record->>'expenses_included')::boolean,
        (prop_record->>'status_last')::text,
        (prop_record->>'agent_email')::text,
        (prop_record->>'publish_on_portals')::boolean,
        (prop_record->>'finished_at')::timestamp,
        (prop_record->>'internal_id')::text,
        (prop_record->>'pulppo_created_at')::timestamp,
        (prop_record->>'pulppo_updated_at')::timestamp,
        now()
      );
      
      inserted_count := inserted_count + 1;
    END IF;
  END LOOP;
  
  RAISE NOTICE 'Smart staging: % of % properties had changes and were staged', 
    inserted_count, jsonb_array_length(p_rows);
  
  RETURN inserted_count;
END;
$$;

-- Function to insert only media for changed properties
CREATE OR REPLACE FUNCTION zp_sync.zp_stage_media_smart(p_rows jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  inserted_count integer := 0;
  media_record jsonb;
  property_changed boolean;
BEGIN
  -- Only insert media for properties that are in staging (i.e., changed)
  FOR media_record IN SELECT * FROM jsonb_array_elements(p_rows)
  LOOP
    -- Check if this property is in staging (meaning it changed)
    SELECT EXISTS (
      SELECT 1 FROM zp_sync.stage_properties
      WHERE run_id = (media_record->>'run_id')::uuid
        AND external_id = (media_record->>'external_property_id')::text
    ) INTO property_changed;
    
    -- Only insert media if property changed
    IF property_changed THEN
      -- Also check if this exact URL already exists for this property
      IF NOT EXISTS (
        SELECT 1 FROM zp_sync.media m
        JOIN zp_sync.properties p ON m.property_id = p.id
        WHERE p.external_id = (media_record->>'external_property_id')::text
          AND m.url = (media_record->>'url')::text
      ) THEN
        INSERT INTO zp_sync.stage_media (
          run_id, external_property_id, media_type, url, order_index,
          is_blueprint_heuristic, metadata_json, created_at
        ) VALUES (
          (media_record->>'run_id')::uuid,
          (media_record->>'external_property_id')::text,
          (media_record->>'media_type')::text,
          (media_record->>'url')::text,
          (media_record->>'order_index')::integer,
          COALESCE((media_record->>'is_blueprint_heuristic')::boolean, false),
          (media_record->'metadata_json')::jsonb,
          now()
        );
        
        inserted_count := inserted_count + 1;
      END IF;
    END IF;
  END LOOP;
  
  RAISE NOTICE 'Smart media staging: % of % media items were new and staged', 
    inserted_count, jsonb_array_length(p_rows);
  
  RETURN inserted_count;
END;
$$;

-- Function to immediately cleanup staging tables after successful merge
CREATE OR REPLACE FUNCTION zp_sync.zp_cleanup_staging_immediate(p_run_id uuid)
RETURNS TABLE(
  properties_deleted integer,
  media_deleted integer,
  space_freed_estimate text
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  props_deleted integer;
  media_deleted integer;
  size_before numeric;
  size_after numeric;
BEGIN
  -- Get size before cleanup
  SELECT pg_total_relation_size('zp_sync.stage_properties') + 
         pg_total_relation_size('zp_sync.stage_media')
  INTO size_before;
  
  -- Delete staging data for this run
  DELETE FROM zp_sync.stage_properties WHERE run_id = p_run_id;
  GET DIAGNOSTICS props_deleted = ROW_COUNT;
  
  DELETE FROM zp_sync.stage_media WHERE run_id = p_run_id;
  GET DIAGNOSTICS media_deleted = ROW_COUNT;
  
  -- Vacuum to actually free the space (important!)
  VACUUM zp_sync.stage_properties;
  VACUUM zp_sync.stage_media;
  
  -- Get size after cleanup
  SELECT pg_total_relation_size('zp_sync.stage_properties') + 
         pg_total_relation_size('zp_sync.stage_media')
  INTO size_after;
  
  RAISE NOTICE 'Staging cleanup: Deleted % properties and % media items, freed ~%', 
    props_deleted, media_deleted, pg_size_pretty((size_before - size_after)::bigint);
  
  RETURN QUERY SELECT 
    props_deleted,
    media_deleted,
    pg_size_pretty((size_before - size_after)::bigint);
END;
$$;

-- Helper function to get properties that changed (for debugging)
CREATE OR REPLACE FUNCTION zp_sync.get_changed_properties_count(p_data jsonb)
RETURNS TABLE(
  total_properties integer,
  changed_properties integer,
  unchanged_properties integer,
  new_properties integer,
  change_percentage numeric
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  total_count integer;
  changed_count integer := 0;
  new_count integer := 0;
  unchanged_count integer := 0;
  prop_record jsonb;
  existing_hash text;
BEGIN
  total_count := jsonb_array_length(p_data);
  
  FOR prop_record IN SELECT * FROM jsonb_array_elements(p_data)
  LOOP
    SELECT hash_relevante INTO existing_hash
    FROM zp_sync.properties
    WHERE external_id = (prop_record->>'external_id')::text
    LIMIT 1;
    
    IF existing_hash IS NULL THEN
      new_count := new_count + 1;
    ELSIF existing_hash != (prop_record->>'hash_relevante')::text THEN
      changed_count := changed_count + 1;
    ELSE
      unchanged_count := unchanged_count + 1;
    END IF;
  END LOOP;
  
  RETURN QUERY SELECT 
    total_count,
    changed_count,
    unchanged_count,
    new_count,
    CASE 
      WHEN total_count > 0 THEN 
        ROUND(((changed_count + new_count)::numeric / total_count * 100), 2)
      ELSE 0
    END;
END;
$$;

-- Create index for faster hash comparison
CREATE INDEX IF NOT EXISTS idx_properties_external_id_hash 
ON zp_sync.properties(external_id, hash_relevante);

-- Add comment explaining the optimization
COMMENT ON FUNCTION zp_sync.zp_stage_properties_smart IS 
'Smart staging function that only inserts properties with changed hashes. 
This prevents staging identical data repeatedly and reduces disk usage by ~99%.
Instead of staging 5000 properties every minute, it only stages the ~20 that actually changed.';