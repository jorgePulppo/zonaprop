-- ULTRA LIBERAL: Generate UPDATE tasks for ANY property change, regardless of status
-- This removes ALL restrictions and generates tasks for any hash change

CREATE OR REPLACE FUNCTION zp_sync.generate_tasks_for_changes_ultra_liberal(p_run_id UUID)
RETURNS TABLE(
  tasks_created INTEGER,
  tasks_updated INTEGER,
  publish_tasks INTEGER,
  unpublish_tasks INTEGER,
  update_tasks INTEGER,
  summary TEXT
) AS $$
DECLARE
  prop_record RECORD;
  task_id UUID;
  tasks_created_count INTEGER := 0;
  publish_count INTEGER := 0;
  unpublish_count INTEGER := 0;
  update_count INTEGER := 0;
  
  field_changes RECORD;
  change_count INTEGER;
BEGIN
  RAISE NOTICE 'Starting ULTRA LIBERAL task generation for run_id: %', p_run_id;
  
  -- Process each property that was updated in this run (ULTRA LIBERAL - NO RESTRICTIONS)
  FOR prop_record IN
    SELECT 
      p.id,
      p.external_id,
      p.hash_relevante,
      p.data_json as old_data,
      sp.hash_relevante as new_hash,
      sp.data_json as new_data,
      -- Check if currently published (for info only)
      EXISTS(
        SELECT 1 FROM portal_links pl 
        WHERE pl.property_id = p.id 
          AND pl.portal_name = 'zonaprop' 
          AND pl.is_active = true
      ) as is_currently_published,
      -- Get company info
      COALESCE(p.data_json #>> '{company,name}', sp.data_json #>> '{company,name}', 'Unknown') as company_name
    FROM properties p
    JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
    WHERE sp.run_id = p_run_id
      AND p.hash_relevante IS DISTINCT FROM sp.hash_relevante -- Only changed properties
  LOOP
    
    RAISE NOTICE 'ULTRA LIBERAL: Processing property % (%) - Hash changed from % to %', 
      prop_record.external_id, prop_record.company_name, 
      LEFT(prop_record.hash_relevante, 8), LEFT(prop_record.new_hash, 8);
    
    -- ULTRA LIBERAL UPDATE TASK - Create for ANY property change, NO RESTRICTIONS
    RAISE NOTICE 'Creating ULTRA LIBERAL UPDATE task for property %', prop_record.external_id;
    
    -- Complete any existing update tasks first
    UPDATE tasks 
    SET status = 'SUPERSEDED', updated_at = now()
    WHERE property_id = prop_record.id 
      AND type = 'UPDATE' 
      AND status IN ('PENDING', 'IN_PROGRESS');
    
    -- Always create new update task for ANY changes (ULTRA LIBERAL - no status checks)
    INSERT INTO tasks (property_id, type, status, priority_score, sla_deadline, metadata_json, created_at) 
    VALUES (
      prop_record.id, 
      'UPDATE', 
      'PENDING',
      7, -- Medium-high priority
      now() + interval '6 hours',
      jsonb_build_object(
        'hash', prop_record.new_hash,
        'reason', 'Property data changed (ULTRA LIBERAL generation - ANY change)',
        'company_name', prop_record.company_name,
        'old_hash', prop_record.hash_relevante,
        'city', COALESCE(prop_record.new_data #>> '{address,city,name}', 'N/A'),
        'price', COALESCE(prop_record.new_data #>> '{listing,price,price}', 'N/A'),
        'currency', COALESCE(prop_record.new_data #>> '{listing,price,currency}', 'N/A'),
        'currently_published', prop_record.is_currently_published,
        'publish_on_portals', COALESCE(prop_record.new_data #>> '{listing,publishOnPortals}', 'null'),
        'status_last', COALESCE(prop_record.new_data #>> '{status,last}', 'unknown'),
        'finished_at', COALESCE(prop_record.new_data #>> '{finishedAt}', 'null'),
        'run_id', p_run_id,
        'generation_method', 'ultra_liberal',
        'restrictions_removed', 'ALL - generates for any hash change'
      ),
      now()
    )
    RETURNING id INTO task_id;
    
    -- Create detailed subitems for each field that changed (if detect_field_changes exists)
    change_count := 0;
    BEGIN
      FOR field_changes IN 
        SELECT * FROM zp_sync.detect_field_changes(prop_record.old_data, prop_record.new_data)
      LOOP
        INSERT INTO task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type, created_at)
        VALUES (
          task_id, 
          field_changes.field_name, 
          field_changes.field_display_name, 
          field_changes.old_value, 
          field_changes.new_value, 
          field_changes.change_type,
          now()
        );
        change_count := change_count + 1;
      END LOOP;
    EXCEPTION WHEN OTHERS THEN
      -- If detect_field_changes doesn't exist, just log it
      RAISE NOTICE 'Could not detect field changes: %', SQLERRM;
      change_count := 0;
    END;
    
    -- Update metadata with change count
    UPDATE tasks 
    SET metadata_json = metadata_json || jsonb_build_object('changes_count', change_count)
    WHERE id = task_id;
    
    RAISE NOTICE 'Created ULTRA LIBERAL UPDATE task with % field changes', change_count;
    
    tasks_created_count := tasks_created_count + 1;
    update_count := update_count + 1;

  END LOOP;

  RAISE NOTICE 'ULTRA LIBERAL task generation complete. Created: %, Update: %', 
    tasks_created_count, update_count;

  -- Return summary
  RETURN QUERY SELECT 
    tasks_created_count,
    0, -- tasks_updated  
    publish_count,
    unpublish_count,
    update_count,
    format('ULTRA LIBERAL: Created %s new tasks (%s publish, %s unpublish, %s update) - NO RESTRICTIONS', 
           tasks_created_count, publish_count, unpublish_count, update_count) as summary;
END;
$$ LANGUAGE plpgsql;

-- Replace the main function to use ULTRA liberal generation
CREATE OR REPLACE FUNCTION public.zp_generate_tasks(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result RECORD;
BEGIN
  RAISE NOTICE 'Generating tasks with ULTRA LIBERAL logic for run_id: %', p_run_id;
  
  -- Use the new ULTRA liberal logic
  SELECT * INTO result FROM zp_sync.generate_tasks_for_changes_ultra_liberal(p_run_id);
  
  RETURN jsonb_build_object(
    'success', true,
    'tasks_created', result.tasks_created,
    'tasks_merged', result.tasks_updated,
    'breakdown', jsonb_build_object(
      'publish', result.publish_tasks,
      'unpublish', result.unpublish_tasks, 
      'update', result.update_tasks
    ),
    'summary', result.summary,
    'method', 'ultra_liberal_task_generation'
  );
END;
$$;

-- Log the change
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes
) VALUES (
  'config_change',
  0,
  now(),
  'Updated task generation to ULTRA LIBERAL mode - creates UPDATE tasks for ANY hash change, NO RESTRICTIONS'
);

COMMENT ON FUNCTION zp_sync.generate_tasks_for_changes_ultra_liberal IS 'ULTRA liberal task generation - creates UPDATE tasks for ANY hash change with NO restrictions whatsoever';