-- Mejorar sistema de detección de cambios relevantes y merge in-place de tareas

-- Función para mergear cambios en tareas existentes
CREATE OR REPLACE FUNCTION zp_sync.merge_task_changes(p_task_id UUID, p_new_data JSONB)
RETURNS VOID AS $$
DECLARE
  task_record RECORD;
  existing_metadata JSONB;
  merged_metadata JSONB;
BEGIN
  -- Obtener tarea existente
  SELECT * INTO task_record FROM tasks WHERE id = p_task_id;
  
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Task % not found', p_task_id;
  END IF;
  
  -- Mergear metadata existente con nuevos datos
  existing_metadata := COALESCE(task_record.metadata_json, '{}'::jsonb);
  merged_metadata := existing_metadata || p_new_data;
  
  -- Actualizar tarea con nuevos datos fusionados
  UPDATE tasks 
  SET 
    metadata_json = merged_metadata,
    updated_at = now()
  WHERE id = p_task_id;
  
  -- Registrar revisión en histórico
  INSERT INTO task_revisions (task_id, revision_type, old_metadata, new_metadata, created_at)
  VALUES (p_task_id, 'MERGE', existing_metadata, merged_metadata, now());
  
  RAISE NOTICE 'Task % merged with new data', p_task_id;
END;
$$ LANGUAGE plpgsql;

-- Función para detectar campos específicos que cambiaron entre dos hashes
CREATE OR REPLACE FUNCTION zp_sync.detect_field_changes(
  old_data JSONB, 
  new_data JSONB,
  field_dictionary JSONB DEFAULT NULL
)
RETURNS TABLE(
  field_name TEXT,
  field_display_name TEXT,
  old_value TEXT,
  new_value TEXT,
  change_type TEXT
) AS $$
DECLARE
  field_config JSONB;
  old_val TEXT;
  new_val TEXT;
BEGIN
  -- Campos relevantes con sus nombres display y paths JSON
  field_config := COALESCE(field_dictionary, jsonb_build_object(
    'title', jsonb_build_object('display', 'Título', 'path', 'listing.title'),
    'description', jsonb_build_object('display', 'Descripción', 'path', 'listing.description'),
    'price', jsonb_build_object('display', 'Precio', 'path', 'listing.price.price'),
    'currency', jsonb_build_object('display', 'Moneda', 'path', 'listing.price.currency'),
    'operation', jsonb_build_object('display', 'Operación', 'path', 'listing.operation'),
    'type', jsonb_build_object('display', 'Tipo de Propiedad', 'path', 'type'),
    'address_street', jsonb_build_object('display', 'Dirección', 'path', 'address.street'),
    'address_apartment', jsonb_build_object('display', 'Departamento', 'path', 'address.apartment'),
    'address_floor', jsonb_build_object('display', 'Piso', 'path', 'address.floor'),
    'city', jsonb_build_object('display', 'Ciudad', 'path', 'address.city.name'),
    'neighborhood', jsonb_build_object('display', 'Barrio', 'path', 'address.neighborhood.name'),
    'province', jsonb_build_object('display', 'Provincia', 'path', 'address.state.name'),
    'suites', jsonb_build_object('display', 'Suites', 'path', 'attributes.suites'),
    'bathrooms', jsonb_build_object('display', 'Baños', 'path', 'attributes.bathrooms'),
    'spaces', jsonb_build_object('display', 'Ambientes', 'path', 'attributes.spaces'),
    'parkings', jsonb_build_object('display', 'Cocheras', 'path', 'attributes.parkings'),
    'total_surface', jsonb_build_object('display', 'Superficie Total', 'path', 'attributes.totalSurface'),
    'roofed_surface', jsonb_build_object('display', 'Superficie Cubierta', 'path', 'attributes.roofedSurface'),
    'year_build', jsonb_build_object('display', 'Año de Construcción', 'path', 'attributes.yearBuild'),
    'condition', jsonb_build_object('display', 'Estado', 'path', 'attributes.condition'),
    'publish_on_portals', jsonb_build_object('display', 'Publicar en Portales', 'path', 'listing.publishOnPortals'),
    'status_last', jsonb_build_object('display', 'Estado', 'path', 'status.last'),
    'finished_at', jsonb_build_object('display', 'Fecha de Finalización', 'path', 'finishedAt')
  ));
  
  -- Iterar por cada campo configurado
  FOR field_name, field_display_name, old_value, new_value, change_type IN
    SELECT 
      key as field_name,
      (value->>'display') as field_display_name,
      COALESCE(old_data #>> string_to_array(value->>'path', '.'), 'NULL') as old_value,
      COALESCE(new_data #>> string_to_array(value->>'path', '.'), 'NULL') as new_value,
      CASE 
        WHEN old_data #>> string_to_array(value->>'path', '.') IS NULL AND new_data #>> string_to_array(value->>'path', '.') IS NOT NULL THEN 'ADDED'
        WHEN old_data #>> string_to_array(value->>'path', '.') IS NOT NULL AND new_data #>> string_to_array(value->>'path', '.') IS NULL THEN 'REMOVED'
        WHEN old_data #>> string_to_array(value->>'path', '.') != new_data #>> string_to_array(value->>'path', '.') THEN 'MODIFIED'
        ELSE 'UNCHANGED'
      END as change_type
    FROM jsonb_each(field_config)
  LOOP
    -- Solo retornar campos que cambiaron
    IF change_type != 'UNCHANGED' THEN
      RETURN NEXT;
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql;

-- Mejorar función de generación de tareas para crear subitems detallados
CREATE OR REPLACE FUNCTION zp_sync.generate_tasks_for_properties_enhanced(p_run_id UUID)
RETURNS TABLE(
  tasks_created INTEGER,
  tasks_merged INTEGER,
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
  tasks_merged_count INTEGER := 0;
  publish_count INTEGER := 0;
  unpublish_count INTEGER := 0;
  update_count INTEGER := 0;
  
  -- Estados para determinar acciones
  should_publish BOOLEAN;
  should_unpublish BOOLEAN;  
  should_update BOOLEAN;
  
  -- Para detectar cambios detallados
  field_changes RECORD;
  change_count INTEGER;
BEGIN
  -- Procesar cada propiedad actualizada en este run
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
      -- Verificar si está actualmente publicada
      EXISTS(
        SELECT 1 FROM portal_links pl 
        WHERE pl.property_id = p.id 
          AND pl.portal_name = 'zonaprop' 
          AND pl.is_active = true
      ) as is_currently_published
    FROM properties p
    JOIN stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
    WHERE sp.run_id = p_run_id
      AND p.hash_relevante IS DISTINCT FROM sp.hash_relevante -- Solo propiedades con cambios
  LOOP
    
    -- Determinar acciones necesarias
    should_publish := (
      prop_record.new_data->>'listing'->'publishOnPortals' = 'true'
      AND (prop_record.new_data->>'status'->'last' != 'cancelled' AND prop_record.new_data->>'status'->'last' != 'completed')
      AND prop_record.new_data->>'finishedAt' IS NULL
      AND NOT prop_record.is_currently_published
    );
    
    should_unpublish := (
      prop_record.is_currently_published
      AND (
        prop_record.new_data->>'listing'->'publishOnPortals' = 'false'
        OR prop_record.new_data->>'status'->'last' IN ('cancelled', 'completed')
        OR prop_record.new_data->>'finishedAt' IS NOT NULL
      )
    );
    
    should_update := (
      prop_record.is_currently_published
      AND prop_record.new_data->>'listing'->'publishOnPortals' = 'true'
      AND (prop_record.new_data->>'status'->'last' != 'cancelled' AND prop_record.new_data->>'status'->'last' != 'completed')
      AND prop_record.new_data->>'finishedAt' IS NULL
      AND prop_record.hash_relevante IS DISTINCT FROM prop_record.new_hash
    );

    -- PUBLISH TASK
    IF should_publish THEN
      SELECT * INTO existing_task 
      FROM tasks 
      WHERE property_id = prop_record.id 
        AND type = 'PUBLISH' 
        AND status IN ('PENDING', 'IN_PROGRESS', 'ON_HOLD');
        
      IF existing_task.id IS NOT NULL THEN
        PERFORM zp_sync.merge_task_changes(existing_task.id, jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property updated before publication',
          'updated_data', prop_record.new_data
        ));
        tasks_merged_count := tasks_merged_count + 1;
      ELSE
        INSERT INTO tasks (property_id, type, metadata_json) 
        VALUES (prop_record.id, 'PUBLISH', jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property needs to be published',
          'city', prop_record.new_data #>> '{address,city,name}',
          'price', prop_record.new_data #>> '{listing,price,price}'
        ))
        RETURNING id INTO task_id;
        tasks_created_count := tasks_created_count + 1;
        publish_count := publish_count + 1;
      END IF;
    END IF;

    -- UNPUBLISH TASK  
    IF should_unpublish THEN
      SELECT * INTO existing_task 
      FROM tasks 
      WHERE property_id = prop_record.id 
        AND type = 'UNPUBLISH' 
        AND status IN ('PENDING', 'IN_PROGRESS', 'ON_HOLD');
        
      IF existing_task.id IS NOT NULL THEN
        PERFORM zp_sync.merge_task_changes(existing_task.id, jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property status changed - needs unpublishing'
        ));
        tasks_merged_count := tasks_merged_count + 1;
      ELSE
        INSERT INTO tasks (property_id, type, metadata_json) 
        VALUES (prop_record.id, 'UNPUBLISH', jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property should no longer be published',
          'previous_status', prop_record.old_data #>> '{status,last}',
          'new_status', prop_record.new_data #>> '{status,last}'
        ))
        RETURNING id INTO task_id;
        tasks_created_count := tasks_created_count + 1;
        unpublish_count := unpublish_count + 1;
      END IF;
    END IF;

    -- UPDATE TASK
    IF should_update THEN
      SELECT * INTO existing_task 
      FROM tasks 
      WHERE property_id = prop_record.id 
        AND type = 'UPDATE' 
        AND status IN ('PENDING', 'IN_PROGRESS', 'ON_HOLD');
        
      IF existing_task.id IS NOT NULL THEN
        PERFORM zp_sync.merge_task_changes(existing_task.id, jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Additional changes detected'
        ));
        tasks_merged_count := tasks_merged_count + 1;
      ELSE
        INSERT INTO tasks (property_id, type, metadata_json) 
        VALUES (prop_record.id, 'UPDATE', jsonb_build_object(
          'hash', prop_record.new_hash,
          'reason', 'Property changes detected',
          'old_hash', prop_record.hash_relevante
        ))
        RETURNING id INTO task_id;
        
        -- Crear subitems detallados para cada campo que cambió
        change_count := 0;
        FOR field_changes IN 
          SELECT * FROM zp_sync.detect_field_changes(prop_record.old_data, prop_record.new_data)
        LOOP
          INSERT INTO task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
          VALUES (task_id, field_changes.field_name, field_changes.field_display_name, 
                  field_changes.old_value, field_changes.new_value, field_changes.change_type);
          change_count := change_count + 1;
        END LOOP;
        
        -- Actualizar metadata con conteo de cambios
        UPDATE tasks 
        SET metadata_json = metadata_json || jsonb_build_object('changes_count', change_count)
        WHERE id = task_id;
        
        tasks_created_count := tasks_created_count + 1;
        update_count := update_count + 1;
      END IF;
    END IF;

  END LOOP;

  -- Retornar resumen
  RETURN QUERY SELECT 
    tasks_created_count,
    tasks_merged_count, 
    publish_count,
    unpublish_count,
    update_count,
    format('Created %s tasks, merged %s existing tasks', 
           tasks_created_count, tasks_merged_count) as summary;
END;
$$ LANGUAGE plpgsql;

-- Actualizar wrapper público para usar la versión mejorada
CREATE OR REPLACE FUNCTION public.zp_generate_tasks(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result RECORD;
BEGIN
  SELECT * INTO result FROM zp_sync.generate_tasks_for_properties_enhanced(p_run_id);
  
  RETURN jsonb_build_object(
    'success', true,
    'tasks_created', result.tasks_created,
    'tasks_merged', result.tasks_merged,
    'breakdown', jsonb_build_object(
      'publish', result.publish_tasks,
      'unpublish', result.unpublish_tasks, 
      'update', result.update_tasks
    ),
    'summary', result.summary
  );
END;
$$;

-- Añadir columnas faltantes a task_subitems para mejor tracking
ALTER TABLE zp_sync.task_subitems ADD COLUMN IF NOT EXISTS field_display_name TEXT;
ALTER TABLE zp_sync.task_subitems ADD COLUMN IF NOT EXISTS change_type TEXT DEFAULT 'MODIFIED';

COMMENT ON FUNCTION zp_sync.merge_task_changes IS 'Fusiona cambios adicionales en tareas existentes y registra en histórico';
COMMENT ON FUNCTION zp_sync.detect_field_changes IS 'Detecta cambios específicos entre dos versiones de datos de propiedad';
COMMENT ON FUNCTION zp_sync.generate_tasks_for_properties_enhanced IS 'Versión mejorada que genera tareas con detección detallada de cambios';