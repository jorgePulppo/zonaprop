-- Funciones de lock faltantes

-- Función para adquirir lock
CREATE OR REPLACE FUNCTION public.zp_lock_acquire(p_force boolean DEFAULT false)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  current_lock RECORD;
  new_run_id UUID;
BEGIN
  new_run_id := gen_random_uuid();
  
  SELECT * INTO current_lock FROM zp_sync.sync_lock WHERE id = 1 FOR UPDATE;
  
  IF current_lock.is_locked = true AND p_force = false THEN
    RETURN jsonb_build_object(
      'success', false, 
      'message', 'Already locked',
      'locked_at', current_lock.locked_at,
      'run_id', current_lock.run_id
    );
  END IF;
  
  UPDATE zp_sync.sync_lock 
  SET is_locked = true, locked_at = now(), run_id = new_run_id 
  WHERE id = 1;
  
  RETURN jsonb_build_object(
    'success', true, 
    'message', 'Lock acquired',
    'run_id', new_run_id
  );
END;
$$;

-- Función para liberar lock
CREATE OR REPLACE FUNCTION public.zp_lock_release()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  UPDATE zp_sync.sync_lock 
  SET is_locked = false, locked_at = NULL, run_id = NULL 
  WHERE id = 1;
  
  RETURN jsonb_build_object(
    'success', true, 
    'message', 'Lock released'
  );
END;
$$;

-- Función para obtener último run_id
CREATE OR REPLACE FUNCTION public.zp_get_latest_run_id()
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  latest_run uuid;
BEGIN
  -- Buscar en staging_properties primero
  SELECT run_id INTO latest_run 
  FROM zp_sync.stage_properties 
  ORDER BY created_at DESC 
  LIMIT 1;
  
  -- Si no hay staging, buscar en sync_logs
  IF latest_run IS NULL THEN
    SELECT run_id INTO latest_run 
    FROM zp_sync.sync_lock 
    WHERE run_id IS NOT NULL 
    LIMIT 1;
  END IF;
  
  -- Si aún no hay, generar uno nuevo
  IF latest_run IS NULL THEN
    latest_run := gen_random_uuid();
  END IF;
  
  RETURN latest_run;
END;
$$;

-- Función simple para health check
CREATE OR REPLACE FUNCTION public.simple_health_check()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  prop_count integer;
  task_count integer;
BEGIN
  SELECT COUNT(*) INTO prop_count FROM zp_sync.properties;
  SELECT COUNT(*) INTO task_count FROM zp_sync.tasks WHERE status != 'DONE';
  
  RETURN jsonb_build_object(
    'success', true,
    'total_properties', prop_count,
    'pending_tasks', task_count,
    'status', 'ok',
    'timestamp', now()
  );
END;
$$;

-- Función para insertar propiedades en staging (versión compatible)
CREATE OR REPLACE FUNCTION zp_sync.zp_stage_properties_insert(p_rows jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  inserted_count integer;
  prop_data jsonb;
BEGIN
  inserted_count := 0;
  
  -- Procesar cada propiedad
  FOR prop_data IN SELECT * FROM jsonb_array_elements(p_rows)
  LOOP
    INSERT INTO zp_sync.stage_properties (
      run_id, external_id, source, data_json, hash_relevante,
      title, description, price, currency, operation_type, property_type,
      city, neighborhood, province, created_at
    ) VALUES (
      (prop_data->>'run_id')::uuid,
      (prop_data->>'external_id')::text,
      COALESCE((prop_data->>'source')::text, 'pulppo'),
      (prop_data->'data_json')::jsonb,
      (prop_data->>'hash_relevante')::text,
      (prop_data->>'title')::text,
      (prop_data->>'description')::text,
      (prop_data->>'price')::numeric,
      (prop_data->>'currency')::text,
      (prop_data->>'operation_type')::text,
      (prop_data->>'property_type')::text,
      (prop_data->>'city')::text,
      (prop_data->>'neighborhood')::text,
      (prop_data->>'province')::text,
      now()
    );
    
    inserted_count := inserted_count + 1;
  END LOOP;
  
  RETURN inserted_count;
END;
$$;

-- Función para insertar media en staging
CREATE OR REPLACE FUNCTION zp_sync.zp_stage_media_insert(p_rows jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  inserted_count integer;
  media_data jsonb;
BEGIN
  inserted_count := 0;
  
  FOR media_data IN SELECT * FROM jsonb_array_elements(p_rows)
  LOOP
    INSERT INTO zp_sync.stage_media (
      run_id, external_property_id, media_type, url, order_index, created_at
    ) VALUES (
      (media_data->>'run_id')::uuid,
      (media_data->>'external_property_id')::text,
      (media_data->>'media_type')::text,
      (media_data->>'url')::text,
      COALESCE((media_data->>'order_index')::integer, 0),
      now()
    );
    
    inserted_count := inserted_count + 1;
  END LOOP;
  
  RETURN inserted_count;
END;
$$;

-- Permisos
GRANT EXECUTE ON FUNCTION public.zp_lock_acquire TO service_role;
GRANT EXECUTE ON FUNCTION public.zp_lock_release TO service_role;
GRANT EXECUTE ON FUNCTION public.zp_get_latest_run_id TO service_role, authenticated;
GRANT EXECUTE ON FUNCTION public.simple_health_check TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION zp_sync.zp_stage_properties_insert TO service_role;
GRANT EXECUTE ON FUNCTION zp_sync.zp_stage_media_insert TO service_role;