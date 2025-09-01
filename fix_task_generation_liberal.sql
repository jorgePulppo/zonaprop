-- Fix task generation to be more liberal - generate UPDATE tasks for ANY property change
-- This ensures we capture all property changes regardless of publication status

CREATE OR REPLACE FUNCTION zp_sync.generate_tasks_for_changes_liberal(p_run_id UUID)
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
  
  should_publish BOOLEAN;
  should_unpublish BOOLEAN;  
  should_update BOOLEAN;
  
  field_changes RECORD;
  change_count INTEGER;
BEGIN
  RAISE NOTICE 'Starting LIBERAL task generation for run_id: %', p_run_id;
  
  -- Process each property that was updated in this run (MORE LIBERAL APPROACH)
  FOR prop_record IN
    SELECT 
      p.id,
      p.external_id,
      p.hash_relevante,
      p.data_json as old_data,
      sp.hash_relevante as new_hash,
      sp.data_json as new_data,
      -- Check if currently published
      EXISTS(
        SELECT 1 FROM portal_links pl 
        WHERE pl.property_id = p.id 
          AND pl.portal_name = 'zonaprop' 
          AND pl.is_active = true
      ) as is_currently_published,
      -- Get company info
      COALESCE(p.data_json #>> '{company,name}', 'Unknown') as company_name
    FROM properties p
    JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
    WHERE sp.run_id = p_run_id
      AND p.hash_relevante IS DISTINCT FROM sp.hash_relevante -- Only changed properties
  LOOP
    
    RAISE NOTICE 'Processing property % (%) - Hash changed from % to %', 
      prop_record.external_id, prop_record.company_name, 
      LEFT(prop_record.hash_relevante, 8), LEFT(prop_record.new_hash, 8);
    
    -- LIBERAL: Determine required actions (more permissive)
    should_publish := (
      (prop_record.new_data #>> '{listing,publishOnPortals}')::boolean = true
      AND prop_record.new_data #>> '{status,last}' NOT IN ('cancelled', 'completed')
      AND prop_record.new_data #>> '{finishedAt}' IS NULL
      AND NOT prop_record.is_currently_published
    );
    
    should_unpublish := (
      prop_record.is_currently_published
      AND (
        (prop_record.new_data #>> '{listing,publishOnPortals}')::boolean = false
        OR prop_record.new_data #>> '{status,last}' IN ('cancelled', 'completed')
        OR prop_record.new_data #>> '{finishedAt}' IS NOT NULL
      )
    );
    
    -- LIBERAL: Generate UPDATE task for ANY property change, not just published ones
    should_update := (
      -- Old restrictive logic: prop_record.is_currently_published
      -- New liberal logic: Generate task for any change
      true -- Always generate UPDATE task for any property change
      AND prop_record.new_data #>> '{status,last}' NOT IN ('cancelled', 'completed')
      AND prop_record.new_data #>> '{finishedAt}' IS NULL
    );

    -- PUBLISH TASK
    IF should_publish THEN
      RAISE NOTICE 'Creating PUBLISH task for property %', prop_record.external_id;
      
      -- Complete any existing publish tasks first
      UPDATE tasks 
      SET status = 'SUPERSEDED', updated_at = now()
      WHERE property_id = prop_record.id 
        AND type = 'PUBLISH' 
        AND status IN ('PENDING', 'IN_PROGRESS');
        
      -- Always create new publish task
      INSERT INTO tasks (property_id, type, status, priority_score, sla_deadline, metadata_json, created_at) 
      VALUES (
        prop_record.id, 
        'PUBLISH', 
        'PENDING',
        8, -- High priority
        now() + interval '4 hours',
        jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property needs to be published',
          'company_name', prop_record.company_name,
          'city', prop_record.new_data #>> '{address,city,name}',
          'price', prop_record.new_data #>> '{listing,price,price}',
          'currency', prop_record.new_data #>> '{listing,price,currency}',
          'operation', prop_record.new_data #>> '{listing,operation}',
          'run_id', p_run_id,
          'generation_method', 'liberal'
        ),
        now()
      )
      RETURNING id INTO task_id;
      
      tasks_created_count := tasks_created_count + 1;
      publish_count := publish_count + 1;
    END IF;

    -- UNPUBLISH TASK  
    IF should_unpublish THEN
      RAISE NOTICE 'Creating UNPUBLISH task for property %', prop_record.external_id;
      
      -- Complete any existing unpublish tasks first
      UPDATE tasks 
      SET status = 'SUPERSEDED', updated_at = now()
      WHERE property_id = prop_record.id 
        AND type = 'UNPUBLISH' 
        AND status IN ('PENDING', 'IN_PROGRESS');
        
      -- Always create new unpublish task
      INSERT INTO tasks (property_id, type, status, priority_score, sla_deadline, metadata_json, created_at) 
      VALUES (
        prop_record.id, 
        'UNPUBLISH', 
        'PENDING',
        9, -- High priority
        now() + interval '2 hours',
        jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property should no longer be published',
          'company_name', prop_record.company_name,
          'previous_status', prop_record.old_data #>> '{status,last}',
          'new_status', prop_record.new_data #>> '{status,last}',
          'run_id', p_run_id,
          'generation_method', 'liberal'
        ),
        now()
      )
      RETURNING id INTO task_id;
      
      tasks_created_count := tasks_created_count + 1;
      unpublish_count := unpublish_count + 1;
    END IF;

    -- LIBERAL UPDATE TASK (create for any property change)
    IF should_update THEN
      RAISE NOTICE 'Creating LIBERAL UPDATE task for property %', prop_record.external_id;
      
      -- Complete any existing update tasks first
      UPDATE tasks 
      SET status = 'SUPERSEDED', updated_at = now()
      WHERE property_id = prop_record.id 
        AND type = 'UPDATE' 
        AND status IN ('PENDING', 'IN_PROGRESS');
      
      -- Always create new update task for ANY changes (liberal approach)
      INSERT INTO tasks (property_id, type, status, priority_score, sla_deadline, metadata_json, created_at) 
      VALUES (
        prop_record.id, 
        'UPDATE', 
        'PENDING',
        7, -- Medium-high priority
        now() + interval '6 hours',
        jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property data changed (liberal generation)',
          'company_name', prop_record.company_name,
          'old_hash', prop_record.hash_relevante,
          'city', prop_record.new_data #>> '{address,city,name}',
          'price', prop_record.new_data #>> '{listing,price,price}',
          'currency', prop_record.new_data #>> '{listing,price,currency}',
          'currently_published', prop_record.is_currently_published,
          'publish_on_portals', prop_record.new_data #>> '{listing,publishOnPortals}',
          'run_id', p_run_id,
          'generation_method', 'liberal'
        ),
        now()
      )
      RETURNING id INTO task_id;
      
      -- Create detailed subitems for each field that changed
      change_count := 0;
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
      
      -- Update metadata with change count
      UPDATE tasks 
      SET metadata_json = metadata_json || jsonb_build_object('changes_count', change_count)
      WHERE id = task_id;
      
      RAISE NOTICE 'Created LIBERAL UPDATE task with % field changes', change_count;
      
      tasks_created_count := tasks_created_count + 1;
      update_count := update_count + 1;
    END IF;

  END LOOP;

  RAISE NOTICE 'LIBERAL task generation complete. Created: %, Publish: %, Unpublish: %, Update: %', 
    tasks_created_count, publish_count, unpublish_count, update_count;

  -- Return summary
  RETURN QUERY SELECT 
    tasks_created_count,
    0, -- tasks_updated  
    publish_count,
    unpublish_count,
    update_count,
    format('LIBERAL: Created %s new tasks (%s publish, %s unpublish, %s update)', 
           tasks_created_count, publish_count, unpublish_count, update_count) as summary;
END;
$$ LANGUAGE plpgsql;

-- Replace the main function to use liberal generation
CREATE OR REPLACE FUNCTION public.zp_generate_tasks(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result RECORD;
BEGIN
  RAISE NOTICE 'Generating tasks with LIBERAL logic for run_id: %', p_run_id;
  
  -- Use the new liberal logic
  SELECT * INTO result FROM zp_sync.generate_tasks_for_changes_liberal(p_run_id);
  
  RETURN jsonb_build_object(
    'success', true,
    'tasks_created', result.tasks_created,
    'tasks_merged', result.tasks_updated, -- Keep compatibility
    'breakdown', jsonb_build_object(
      'publish', result.publish_tasks,
      'unpublish', result.unpublish_tasks, 
      'update', result.update_tasks
    ),
    'summary', result.summary,
    'method', 'liberal_task_generation'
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
  'Updated task generation to LIBERAL mode - creates UPDATE tasks for any property change'
);

COMMENT ON FUNCTION zp_sync.generate_tasks_for_changes_liberal IS 'Liberal task generation - creates UPDATE tasks for ANY property change, not just published ones';