-- Funciones SQL faltantes para el sistema de tasks

-- Función para obtener tasks con detalles
CREATE OR REPLACE FUNCTION public.zp_get_tasks_with_details(
  p_city text DEFAULT NULL,
  p_search text DEFAULT NULL, 
  p_status text DEFAULT NULL,
  p_type text DEFAULT NULL
)
RETURNS TABLE(
  id uuid,
  property_id text,
  type text,
  status text,
  priority_score integer,
  sla_deadline timestamp,
  metadata_json jsonb,
  created_at timestamp,
  updated_at timestamp,
  property_title text,
  property_external_id text,
  property_city text,
  property_price numeric,
  property_currency text
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  RETURN QUERY
  SELECT 
    t.id,
    t.property_id,
    t.type,
    t.status,
    t.priority_score,
    t.sla_deadline,
    t.metadata_json,
    t.created_at,
    t.updated_at,
    p.title as property_title,
    p.external_id as property_external_id,
    p.city as property_city,
    p.price as property_price,
    p.currency as property_currency
  FROM zp_sync.tasks t
  LEFT JOIN zp_sync.properties p ON (p.id::text = t.property_id OR p.external_id = t.property_id)
  WHERE 
    (p_city IS NULL OR p.city ILIKE '%' || p_city || '%')
    AND (p_search IS NULL OR (
      p.title ILIKE '%' || p_search || '%' OR 
      p.external_id ILIKE '%' || p_search || '%' OR
      t.property_id ILIKE '%' || p_search || '%'
    ))
    AND (p_status IS NULL OR t.status = p_status)
    AND (p_type IS NULL OR t.type = p_type)
  ORDER BY t.created_at DESC;
END;
$$;

-- Función para obtener estadísticas de tasks
CREATE OR REPLACE FUNCTION public.zp_get_task_stats()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  result jsonb;
BEGIN
  SELECT jsonb_build_object(
    'total', COUNT(*),
    'pending', COUNT(*) FILTER (WHERE status = 'PENDING'),
    'in_progress', COUNT(*) FILTER (WHERE status = 'IN_PROGRESS'), 
    'done', COUNT(*) FILTER (WHERE status = 'DONE'),
    'by_type', jsonb_build_object(
      'publish', COUNT(*) FILTER (WHERE type = 'PUBLISH'),
      'unpublish', COUNT(*) FILTER (WHERE type = 'UNPUBLISH'),
      'update', COUNT(*) FILTER (WHERE type = 'UPDATE')
    ),
    'sla_breakdown', jsonb_build_object(
      'green', COUNT(*) FILTER (WHERE sla_deadline IS NULL OR sla_deadline > NOW() + INTERVAL '2 hours'),
      'yellow', COUNT(*) FILTER (WHERE sla_deadline <= NOW() + INTERVAL '2 hours' AND sla_deadline > NOW()),
      'red', COUNT(*) FILTER (WHERE sla_deadline <= NOW())
    )
  ) INTO result
  FROM zp_sync.tasks
  WHERE status != 'DONE' OR created_at > NOW() - INTERVAL '7 days';
  
  RETURN result;
END;
$$;

-- Función para completar tasks
CREATE OR REPLACE FUNCTION public.zp_complete_task(
  p_task_id uuid,
  p_task_type text,
  p_zonaprop_url text DEFAULT NULL,
  p_completed_subitems text[] DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  task_record RECORD;
BEGIN
  -- Verificar que la task existe
  SELECT * INTO task_record FROM zp_sync.tasks WHERE id = p_task_id;
  
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Task not found');
  END IF;
  
  -- Actualizar status a DONE
  UPDATE zp_sync.tasks 
  SET 
    status = 'DONE',
    updated_at = NOW(),
    completed_at = NOW(),
    metadata_json = COALESCE(metadata_json, '{}'::jsonb) || 
      jsonb_build_object(
        'completed_at', NOW(),
        'zonaprop_url', p_zonaprop_url,
        'completed_subitems', p_completed_subitems
      )
  WHERE id = p_task_id;
  
  RETURN jsonb_build_object('success', true, 'task_id', p_task_id);
END;
$$;

-- Función para obtener companies
CREATE OR REPLACE FUNCTION public.zp_get_companies()
RETURNS TABLE(company_name text)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  RETURN QUERY
  SELECT DISTINCT 
    COALESCE(p.data_json #>> '{company,name}', 'Unknown') as company_name
  FROM zp_sync.properties p
  WHERE p.data_json #>> '{company,name}' IS NOT NULL
  ORDER BY company_name;
END;
$$;

-- Función básica para generar tasks (versión simple)
CREATE OR REPLACE FUNCTION zp_sync.zp_generate_tasks(p_run_id uuid)
RETURNS TABLE(
  tasks_created integer,
  tasks_merged integer, 
  breakdown jsonb,
  summary text
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  created_count integer := 0;
BEGIN
  -- Crear tasks básicas para propiedades nuevas o modificadas
  INSERT INTO zp_sync.tasks (property_id, type, status, priority_score, metadata_json)
  SELECT 
    sp.external_id,
    'UPDATE'::text,
    'PENDING'::text,
    5,
    jsonb_build_object(
      'run_id', p_run_id,
      'created_by', 'system',
      'property_title', sp.title,
      'changes_detected', true
    )
  FROM zp_sync.stage_properties sp
  WHERE sp.run_id = p_run_id
    AND NOT EXISTS (
      SELECT 1 FROM zp_sync.tasks t 
      WHERE t.property_id = sp.external_id 
        AND t.status IN ('PENDING', 'IN_PROGRESS')
    );
    
  GET DIAGNOSTICS created_count = ROW_COUNT;
  
  RETURN QUERY SELECT 
    created_count,
    0,
    jsonb_build_object('update', created_count, 'publish', 0, 'unpublish', 0),
    format('%s tasks created for run %s', created_count, p_run_id);
END;
$$;

-- Función para merge básico
CREATE OR REPLACE FUNCTION zp_sync.zp_merge_staging_to_final(p_run_id uuid)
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
  result_new integer := 0;
  result_updated integer := 0;
  total_count integer;
BEGIN
  -- Contar staging properties
  SELECT COUNT(*) INTO total_count FROM zp_sync.stage_properties WHERE run_id = p_run_id;
  
  -- Merge properties (simple upsert)
  INSERT INTO zp_sync.properties (
    external_id, source, data_json, hash_relevante,
    title, description, price, currency, operation_type, property_type,
    city, neighborhood, province, created_at, updated_at
  )
  SELECT 
    sp.external_id, sp.source, sp.data_json, sp.hash_relevante,
    sp.title, sp.description, sp.price, sp.currency, sp.operation_type, sp.property_type,
    sp.city, sp.neighborhood, sp.province, sp.created_at, NOW()
  FROM zp_sync.stage_properties sp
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
    city = EXCLUDED.city,
    neighborhood = EXCLUDED.neighborhood,
    province = EXCLUDED.province,
    updated_at = NOW();
    
  GET DIAGNOSTICS result_updated = ROW_COUNT;
  
  -- Clean staging
  DELETE FROM zp_sync.stage_properties WHERE run_id = p_run_id;
  DELETE FROM zp_sync.stage_media WHERE run_id = p_run_id;
  
  RETURN QUERY SELECT 
    result_new,
    result_updated,
    total_count - result_updated,
    total_count,
    0,
    jsonb_build_object('method', 'basic_merge', 'run_id', p_run_id);
END;
$$;

-- Permisos
GRANT EXECUTE ON FUNCTION public.zp_get_tasks_with_details TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.zp_get_task_stats TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.zp_complete_task TO service_role;
GRANT EXECUTE ON FUNCTION public.zp_get_companies TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION zp_sync.zp_generate_tasks TO service_role;
GRANT EXECUTE ON FUNCTION zp_sync.zp_merge_staging_to_final TO service_role;