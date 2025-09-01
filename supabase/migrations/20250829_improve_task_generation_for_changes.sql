-- Improve task generation to always create new tasks for property changes

-- Enhanced function that always creates new tasks for changes (doesn't merge)
CREATE OR REPLACE FUNCTION zp_sync.generate_tasks_for_changes_always_new(p_run_id UUID)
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
  existing_task RECORD;
  task_id UUID;
  tasks_created_count INTEGER := 0;
  tasks_updated_count INTEGER := 0;
  publish_count INTEGER := 0;
  unpublish_count INTEGER := 0;
  update_count INTEGER := 0;
  
  should_publish BOOLEAN;
  should_unpublish BOOLEAN;  
  should_update BOOLEAN;
  
  field_changes RECORD;
  change_count INTEGER;
BEGIN
  RAISE NOTICE 'Starting task generation for run_id: %', p_run_id;
  
  -- Process each property that was updated in this run
  FOR prop_record IN
    SELECT 
      p.id,
      p.external_id,
      p.hash_relevante,
      p.data_json as old_data,
      sp.hash_relevante as new_hash,
      sp.data_json as new_data,
      p.publish_on_portals,
      p.status_last,
      p.finished_at,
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
    
    -- Determine required actions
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
    
    should_update := (
      prop_record.is_currently_published
      AND (prop_record.new_data #>> '{listing,publishOnPortals}')::boolean = true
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
          'run_id', p_run_id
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
          'run_id', p_run_id
        ),
        now()
      )
      RETURNING id INTO task_id;
      
      tasks_created_count := tasks_created_count + 1;
      unpublish_count := unpublish_count + 1;
    END IF;

    -- UPDATE TASK (always create for any property change when published)
    IF should_update THEN
      RAISE NOTICE 'Creating UPDATE task for property %', prop_record.external_id;
      
      -- Complete any existing update tasks first
      UPDATE tasks 
      SET status = 'SUPERSEDED', updated_at = now()
      WHERE property_id = prop_record.id 
        AND type = 'UPDATE' 
        AND status IN ('PENDING', 'IN_PROGRESS');
      
      -- Always create new update task for changes
      INSERT INTO tasks (property_id, type, status, priority_score, sla_deadline, metadata_json, created_at) 
      VALUES (
        prop_record.id, 
        'UPDATE', 
        'PENDING',
        7, -- Medium-high priority
        now() + interval '6 hours',
        jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property data changed and needs update',
          'company_name', prop_record.company_name,
          'old_hash', prop_record.hash_relevante,
          'city', prop_record.new_data #>> '{address,city,name}',
          'price', prop_record.new_data #>> '{listing,price,price}',
          'currency', prop_record.new_data #>> '{listing,price,currency}',
          'run_id', p_run_id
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
      
      RAISE NOTICE 'Created UPDATE task with % field changes', change_count;
      
      tasks_created_count := tasks_created_count + 1;
      update_count := update_count + 1;
    END IF;

  END LOOP;

  RAISE NOTICE 'Task generation complete. Created: %, Publish: %, Unpublish: %, Update: %', 
    tasks_created_count, publish_count, unpublish_count, update_count;

  -- Return summary
  RETURN QUERY SELECT 
    tasks_created_count,
    tasks_updated_count, 
    publish_count,
    unpublish_count,
    update_count,
    format('Created %s new tasks (%s publish, %s unpublish, %s update)', 
           tasks_created_count, publish_count, unpublish_count, update_count) as summary;
END;
$$ LANGUAGE plpgsql;

-- Update the public wrapper to use the new "always create" logic
CREATE OR REPLACE FUNCTION public.zp_generate_tasks_force_new(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result RECORD;
BEGIN
  RAISE NOTICE 'Generating tasks with force-new logic for run_id: %', p_run_id;
  
  SELECT * INTO result FROM zp_sync.generate_tasks_for_changes_always_new(p_run_id);
  
  RETURN jsonb_build_object(
    'success', true,
    'tasks_created', result.tasks_created,
    'tasks_updated', result.tasks_updated,
    'breakdown', jsonb_build_object(
      'publish', result.publish_tasks,
      'unpublish', result.unpublish_tasks, 
      'update', result.update_tasks
    ),
    'summary', result.summary,
    'method', 'force_new_tasks'
  );
END;
$$;

-- Create a function to detect if a property has significant changes requiring new tasks
CREATE OR REPLACE FUNCTION zp_sync.has_significant_changes(old_data JSONB, new_data JSONB)
RETURNS boolean
LANGUAGE plpgsql
AS $$
DECLARE
  significant_fields TEXT[] := ARRAY[
    'listing.price.price',
    'listing.title', 
    'listing.description',
    'listing.operation',
    'listing.publishOnPortals',
    'status.last',
    'finishedAt',
    'address.street',
    'address.city.name',
    'attributes.suites',
    'attributes.bathrooms',
    'attributes.spaces',
    'attributes.totalSurface'
  ];
  field TEXT;
BEGIN
  -- Check each significant field for changes
  FOREACH field IN ARRAY significant_fields
  LOOP
    IF old_data #>> string_to_array(field, '.') IS DISTINCT FROM new_data #>> string_to_array(field, '.') THEN
      RETURN true;
    END IF;
  END LOOP;
  
  RETURN false;
END;
$$;

COMMENT ON FUNCTION zp_sync.generate_tasks_for_changes_always_new IS 'Always creates new tasks for property changes, superseding old ones';
COMMENT ON FUNCTION public.zp_generate_tasks_force_new IS 'Public wrapper that forces new task creation for all property changes';
COMMENT ON FUNCTION zp_sync.has_significant_changes IS 'Determines if property changes are significant enough to warrant new tasks';