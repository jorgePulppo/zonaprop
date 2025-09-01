-- Create a comprehensive change tracking system (FIXED SYNTAX)
-- This captures exactly what changed between sync runs

-- Table to store property changes with detailed diff information
CREATE TABLE IF NOT EXISTS zp_sync.property_changes (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  run_id UUID NOT NULL,
  property_id UUID,
  external_id TEXT NOT NULL,
  source TEXT NOT NULL,
  change_type TEXT NOT NULL, -- 'field_change', 'new_property', 'status_change'
  
  -- Field-level change tracking
  field_name TEXT, -- e.g., 'listing.price.price', 'status.last', 'address.street'
  field_display_name TEXT, -- e.g., 'Precio', 'Estado', 'Dirección'
  old_value TEXT,
  new_value TEXT,
  
  -- JSON comparison
  old_data_json JSONB,
  new_data_json JSONB,
  old_hash TEXT,
  new_hash TEXT,
  
  -- Change metadata
  change_significance TEXT DEFAULT 'medium', -- 'low', 'medium', 'high', 'critical'
  requires_action BOOLEAN DEFAULT false,
  
  created_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- Create indexes separately
CREATE INDEX IF NOT EXISTS idx_property_changes_run_id ON zp_sync.property_changes(run_id);
CREATE INDEX IF NOT EXISTS idx_property_changes_property_id ON zp_sync.property_changes(property_id);
CREATE INDEX IF NOT EXISTS idx_property_changes_external_id ON zp_sync.property_changes(external_id, source);
CREATE INDEX IF NOT EXISTS idx_property_changes_change_type ON zp_sync.property_changes(change_type);
CREATE INDEX IF NOT EXISTS idx_property_changes_requires_action ON zp_sync.property_changes(requires_action);
CREATE INDEX IF NOT EXISTS idx_property_changes_significance ON zp_sync.property_changes(change_significance);

-- Enhanced function to detect and record detailed field changes
CREATE OR REPLACE FUNCTION zp_sync.record_property_changes(p_run_id UUID)
RETURNS TABLE(
  changes_recorded INTEGER,
  high_priority_changes INTEGER,
  properties_affected INTEGER
) AS $$
DECLARE
  prop_record RECORD;
  field_change RECORD;
  changes_count INTEGER := 0;
  high_priority_count INTEGER := 0;
  properties_count INTEGER := 0;
BEGIN
  RAISE NOTICE 'Recording detailed property changes for run_id: %', p_run_id;
  
  -- Process each property that changed in this run
  FOR prop_record IN
    SELECT 
      p.id as property_id,
      p.external_id,
      p.source,
      p.hash_relevante as old_hash,
      p.data_json as old_data,
      sp.hash_relevante as new_hash,
      sp.data_json as new_data
    FROM zp_sync.properties p
    JOIN zp_sync.stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
    WHERE sp.run_id = p_run_id
      AND p.hash_relevante IS DISTINCT FROM sp.hash_relevante
  LOOP
    
    properties_count := properties_count + 1;
    
    RAISE NOTICE 'Recording changes for property: %', prop_record.external_id;
    
    -- Record overall property change
    INSERT INTO zp_sync.property_changes (
      run_id, property_id, external_id, source, change_type,
      old_data_json, new_data_json, old_hash, new_hash,
      change_significance, requires_action
    ) VALUES (
      p_run_id, 
      prop_record.property_id,
      prop_record.external_id, 
      prop_record.source, 
      'property_update',
      prop_record.old_data,
      prop_record.new_data,
      prop_record.old_hash,
      prop_record.new_hash,
      'medium',
      true
    );
    
    changes_count := changes_count + 1;
    
    -- Record detailed field-level changes
    FOR field_change IN 
      SELECT * FROM zp_sync.detect_detailed_field_changes(
        prop_record.old_data, 
        prop_record.new_data
      )
    LOOP
      INSERT INTO zp_sync.property_changes (
        run_id, property_id, external_id, source, change_type,
        field_name, field_display_name, old_value, new_value,
        change_significance, requires_action
      ) VALUES (
        p_run_id,
        prop_record.property_id, 
        prop_record.external_id,
        prop_record.source,
        'field_change',
        field_change.field_name,
        field_change.field_display_name,
        field_change.old_value,
        field_change.new_value,
        field_change.significance,
        field_change.requires_action
      );
      
      changes_count := changes_count + 1;
      
      IF field_change.significance = 'high' OR field_change.significance = 'critical' THEN
        high_priority_count := high_priority_count + 1;
      END IF;
    END LOOP;
  END LOOP;
  
  RAISE NOTICE 'Recorded % changes for % properties (% high priority)', 
    changes_count, properties_count, high_priority_count;
  
  RETURN QUERY SELECT changes_count, high_priority_count, properties_count;
END;
$$ LANGUAGE plpgsql;

-- Enhanced field change detection with significance levels
CREATE OR REPLACE FUNCTION zp_sync.detect_detailed_field_changes(
  old_data JSONB, 
  new_data JSONB
)
RETURNS TABLE(
  field_name TEXT,
  field_display_name TEXT,
  old_value TEXT,
  new_value TEXT,
  significance TEXT,
  requires_action BOOLEAN
) AS $$
DECLARE
  field_config RECORD;
  old_val TEXT;
  new_val TEXT;
BEGIN
  -- Define field mappings with significance levels
  FOR field_config IN
    SELECT * FROM (VALUES
      -- Critical changes (affect publication immediately)
      ('listing.price.price', 'Precio', 'critical', true),
      ('status.last', 'Estado', 'critical', true),
      ('listing.publishOnPortals', 'Publicar en Portales', 'critical', true),
      ('finishedAt', 'Fecha Finalización', 'critical', true),
      
      -- High priority changes (visible to users)  
      ('listing.title', 'Título', 'high', true),
      ('listing.description', 'Descripción', 'high', true),
      ('listing.operation', 'Operación', 'high', true),
      ('address.street', 'Dirección', 'high', true),
      ('address.city.name', 'Ciudad', 'high', true),
      
      -- Medium priority changes
      ('attributes.suites', 'Ambientes', 'medium', true),
      ('attributes.bathrooms', 'Baños', 'medium', true),
      ('attributes.spaces', 'Ambientes', 'medium', true),
      ('attributes.totalSurface', 'Superficie Total', 'medium', true),
      ('listing.price.currency', 'Moneda', 'medium', true),
      
      -- Low priority changes (metadata)
      ('updatedAt', 'Última Actualización', 'low', false),
      ('listing.contactPhone', 'Teléfono', 'low', false),
      ('listing.contactEmail', 'Email', 'low', false)
    ) AS t(path, display_name, priority, action_required)
  LOOP
    -- Extract old and new values
    old_val := old_data #>> string_to_array(field_config.path, '.');
    new_val := new_data #>> string_to_array(field_config.path, '.');
    
    -- Check if values are different
    IF old_val IS DISTINCT FROM new_val THEN
      RETURN QUERY SELECT 
        field_config.path,
        field_config.display_name,
        COALESCE(old_val, 'NULL'),
        COALESCE(new_val, 'NULL'),
        field_config.priority,
        field_config.action_required;
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql;

-- Updated task generation that uses change tracking
CREATE OR REPLACE FUNCTION zp_sync.generate_tasks_with_change_tracking(p_run_id UUID)
RETURNS TABLE(
  tasks_created INTEGER,
  tasks_updated INTEGER,
  publish_tasks INTEGER,
  unpublish_tasks INTEGER,
  update_tasks INTEGER,
  changes_recorded INTEGER,
  summary TEXT
) AS $$
DECLARE
  change_tracking_result RECORD;
  task_generation_result RECORD;
  notification_id UUID;
BEGIN
  RAISE NOTICE 'Generating tasks with change tracking for run_id: %', p_run_id;
  
  -- Step 1: Record all changes BEFORE generating tasks
  SELECT * INTO change_tracking_result 
  FROM zp_sync.record_property_changes(p_run_id);
  
  -- Step 2: Generate tasks using ultra liberal logic
  SELECT * INTO task_generation_result 
  FROM zp_sync.generate_tasks_for_changes_ultra_liberal(p_run_id);
  
  -- Step 3: Create notification with change details if tasks were created
  IF task_generation_result.tasks_created > 0 THEN
    SELECT zp_sync.notify_tasks_created_with_changes(
      task_generation_result.tasks_created,
      jsonb_build_object(
        'publish', task_generation_result.publish_tasks,
        'unpublish', task_generation_result.unpublish_tasks, 
        'update', task_generation_result.update_tasks
      ),
      p_run_id,
      change_tracking_result.changes_recorded,
      change_tracking_result.high_priority_changes,
      now()
    ) INTO notification_id;
  END IF;
  
  RETURN QUERY SELECT 
    task_generation_result.tasks_created,
    task_generation_result.tasks_updated,
    task_generation_result.publish_tasks,
    task_generation_result.unpublish_tasks,
    task_generation_result.update_tasks,
    change_tracking_result.changes_recorded,
    format('Created %s tasks from %s property changes (%s high priority)', 
           task_generation_result.tasks_created, 
           change_tracking_result.changes_recorded,
           change_tracking_result.high_priority_changes) as summary;
END;
$$ LANGUAGE plpgsql;

-- Enhanced notification function that includes change details
CREATE OR REPLACE FUNCTION zp_sync.notify_tasks_created_with_changes(
  p_tasks_created INTEGER,
  p_breakdown JSONB,
  p_run_id UUID,
  p_changes_recorded INTEGER,
  p_high_priority_changes INTEGER,
  p_sync_timestamp TIMESTAMP WITH TIME ZONE DEFAULT now()
) RETURNS UUID AS $$
DECLARE
  notification_content RECORD;
  notification_id UUID;
  recipients TEXT[] := ARRAY['jorge@pulppo.com', 'admin@pulppo.com']; -- Change these emails
  change_details TEXT;
BEGIN
  -- Skip if no tasks created
  IF p_tasks_created = 0 THEN
    RAISE NOTICE 'No tasks created, skipping notification';
    RETURN NULL;
  END IF;
  
  -- Get sample of high priority changes for notification
  SELECT string_agg(
    '• ' || field_display_name || ': "' || old_value || '" → "' || new_value || '"', 
    E'\n' 
    ORDER BY 
      CASE change_significance 
        WHEN 'critical' THEN 1 
        WHEN 'high' THEN 2 
        ELSE 3 
      END
  ) INTO change_details
  FROM zp_sync.property_changes 
  WHERE run_id = p_run_id 
    AND change_type = 'field_change'
    AND change_significance IN ('critical', 'high')
  LIMIT 10;
  
  -- Generate enhanced notification content
  SELECT 
    '🔔 Nuevas Tareas: ' || p_tasks_created || 
    CASE WHEN p_tasks_created = 1 THEN ' tarea creada' ELSE ' tareas creadas' END ||
    ' (' || p_changes_recorded || ' cambios detectados)' as subject,
    
    E'Se han generado ' || p_tasks_created || ' nuevas tareas de sincronización:\n\n' ||
    '📊 RESUMEN:\n' ||
    '• Publicar: ' || COALESCE((p_breakdown->>'publish')::TEXT, '0') || ' tareas\n' ||
    '• Actualizar: ' || COALESCE((p_breakdown->>'update')::TEXT, '0') || ' tareas\n' ||
    '• Despublicar: ' || COALESCE((p_breakdown->>'unpublish')::TEXT, '0') || ' tareas\n\n' ||
    '🔍 CAMBIOS DETECTADOS:\n' ||
    '• Total cambios: ' || p_changes_recorded || E'\n' ||
    '• Alta prioridad: ' || p_high_priority_changes || E'\n\n' ||
    CASE 
      WHEN change_details IS NOT NULL THEN 
        '📋 PRINCIPALES CAMBIOS:\n' || change_details || E'\n\n'
      ELSE ''
    END ||
    '📅 Fecha/Hora: ' || to_char(p_sync_timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires', 
                                'DD/MM/YYYY HH24:MI:SS "hs"') || E'\n' ||
    '🔍 Run ID: ' || p_run_id || E'\n\n' ||
    '👉 Ingresa al dashboard para procesar las tareas.\n\n' ||
    '🤖 Notificación automática de Pulppo Sync' as message_body
  INTO notification_content;
  
  -- Create the enhanced notification
  SELECT zp_sync.create_email_notification(
    'task_created_with_changes',
    recipients,
    notification_content.subject,
    notification_content.message_body,
    jsonb_build_object(
      'tasks_created', p_tasks_created,
      'breakdown', p_breakdown,
      'run_id', p_run_id,
      'sync_timestamp', p_sync_timestamp,
      'changes_recorded', p_changes_recorded,
      'high_priority_changes', p_high_priority_changes
    )
  ) INTO notification_id;
  
  RETURN notification_id;
END;
$$ LANGUAGE plpgsql;

-- Replace main task generation function to use change tracking
CREATE OR REPLACE FUNCTION public.zp_generate_tasks(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result RECORD;
BEGIN
  RAISE NOTICE 'Generating tasks with comprehensive change tracking for run_id: %', p_run_id;
  
  -- Use the new change tracking function
  SELECT * INTO result FROM zp_sync.generate_tasks_with_change_tracking(p_run_id);
  
  RETURN jsonb_build_object(
    'success', true,
    'tasks_created', result.tasks_created,
    'tasks_merged', result.tasks_updated,
    'breakdown', jsonb_build_object(
      'publish', result.publish_tasks,
      'unpublish', result.unpublish_tasks, 
      'update', result.update_tasks
    ),
    'changes_recorded', result.changes_recorded,
    'summary', result.summary,
    'method', 'ultra_liberal_with_change_tracking'
  );
END;
$$;

-- Create a public view to see property changes
CREATE OR REPLACE VIEW public.property_changes_summary AS
SELECT 
  pc.run_id,
  pc.external_id,
  pc.field_display_name,
  pc.old_value,
  pc.new_value,
  pc.change_significance,
  pc.requires_action,
  pc.created_at,
  -- Get company name from the property data
  COALESCE(pc.new_data_json #>> '{company,name}', 'Unknown') as company_name
FROM zp_sync.property_changes pc
WHERE pc.change_type = 'field_change'
  AND pc.created_at > now() - interval '7 days'
ORDER BY pc.created_at DESC, pc.change_significance DESC;

-- Grant permissions
GRANT SELECT ON public.property_changes_summary TO anon;
GRANT SELECT ON public.property_changes_summary TO authenticated;

-- Log the system creation
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes
) VALUES (
  'config_change',
  0,
  now(),
  'Created comprehensive change tracking system with fixed syntax'
);

COMMENT ON TABLE zp_sync.property_changes IS 'Detailed change tracking for property updates';
COMMENT ON FUNCTION zp_sync.record_property_changes IS 'Records detailed property changes before merge';
COMMENT ON VIEW public.property_changes_summary IS 'Public view of recent property changes with details';