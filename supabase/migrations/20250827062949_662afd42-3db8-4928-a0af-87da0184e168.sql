-- Funciones RPC para consultar tasks desde edge functions

-- Función para obtener tareas con filtros
CREATE OR REPLACE FUNCTION public.zp_get_tasks(
  p_type TEXT DEFAULT NULL,
  p_status TEXT DEFAULT NULL, 
  p_city TEXT DEFAULT NULL,
  p_search TEXT DEFAULT NULL
)
RETURNS TABLE(
  id UUID,
  property_id UUID,
  type TEXT,
  status TEXT,
  priority_score INTEGER,
  sla_deadline TIMESTAMPTZ,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  metadata_json JSONB,
  property_title TEXT,
  property_description TEXT,
  property_address TEXT,
  property_city TEXT,
  property_price NUMERIC,
  property_currency TEXT,
  property_operation_type TEXT,
  property_internal_id TEXT,
  property_suites INTEGER,
  property_bathrooms INTEGER,
  property_surface NUMERIC,
  portal_url TEXT,
  data_json JSONB
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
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
    t.created_at,
    t.updated_at,
    t.metadata_json,
    p.title as property_title,
    p.description as property_description,
    CASE 
      WHEN p.address_is_rounded THEN p.address_public_street 
      ELSE p.address_street 
    END as property_address,
    p.city as property_city,
    p.price as property_price,
    p.currency as property_currency,
    p.operation_type as property_operation_type,
    p.internal_id as property_internal_id,
    p.suites as property_suites,
    p.bathrooms as property_bathrooms,
    COALESCE(p.total_surface, p.roofed_surface) as property_surface,
    pl.url as portal_url,
    p.data_json
  FROM tasks t
  LEFT JOIN properties p ON t.property_id = p.id
  LEFT JOIN portal_links pl ON p.id = pl.property_id AND pl.is_active = true AND pl.portal_name = 'zonaprop'
  WHERE 
    (p_type IS NULL OR t.type = p_type) AND
    (p_status IS NULL OR t.status = p_status) AND
    (p_city IS NULL OR p.city = p_city) AND
    (p_search IS NULL OR (
      p.title ILIKE '%' || p_search || '%' OR 
      p.address_street ILIKE '%' || p_search || '%' OR 
      p.address_public_street ILIKE '%' || p_search || '%' OR 
      p.internal_id ILIKE '%' || p_search || '%'
    ))
  ORDER BY t.sla_deadline ASC;
END;
$$;

-- Función para obtener estadísticas de tareas
CREATE OR REPLACE FUNCTION public.zp_get_task_stats()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result JSONB;
BEGIN
  SELECT jsonb_build_object(
    'total', COUNT(*),
    'pending', COUNT(*) FILTER (WHERE status = 'PENDING'),
    'in_progress', COUNT(*) FILTER (WHERE status = 'IN_PROGRESS'),
    'on_hold', COUNT(*) FILTER (WHERE status = 'ON_HOLD'),
    'done', COUNT(*) FILTER (WHERE status = 'DONE'),
    'by_type', jsonb_build_object(
      'publish', COUNT(*) FILTER (WHERE type = 'PUBLISH'),
      'unpublish', COUNT(*) FILTER (WHERE type = 'UNPUBLISH'),
      'update', COUNT(*) FILTER (WHERE type = 'UPDATE')
    ),
    'sla_breakdown', jsonb_build_object(
      'red', COUNT(*) FILTER (WHERE sla_deadline <= NOW() + INTERVAL '2 hours'),
      'yellow', COUNT(*) FILTER (WHERE sla_deadline > NOW() + INTERVAL '2 hours' AND sla_deadline <= NOW() + INTERVAL '16 hours'),
      'green', COUNT(*) FILTER (WHERE sla_deadline > NOW() + INTERVAL '16 hours')
    )
  ) INTO result
  FROM tasks;
  
  RETURN result;
END;
$$;

-- Función para completar tareas
CREATE OR REPLACE FUNCTION public.zp_complete_task(
  p_task_id UUID,
  p_task_type TEXT,
  p_zonaprop_url TEXT DEFAULT NULL,
  p_completed_subitems TEXT[] DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  v_property_id UUID;
BEGIN
  -- Update task status
  UPDATE tasks 
  SET status = 'DONE', updated_at = NOW() 
  WHERE id = p_task_id
  RETURNING property_id INTO v_property_id;
  
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Task not found');
  END IF;

  -- Handle task-specific completion logic
  IF p_task_type = 'PUBLISH' AND p_zonaprop_url IS NOT NULL THEN
    -- Create portal link
    INSERT INTO portal_links (property_id, portal_name, url, is_active, created_at, updated_at)
    VALUES (v_property_id, 'zonaprop', p_zonaprop_url, true, NOW(), NOW());
    
  ELSIF p_task_type = 'UNPUBLISH' THEN
    -- Deactivate portal links
    UPDATE portal_links 
    SET is_active = false, updated_at = NOW()
    WHERE property_id = v_property_id AND portal_name = 'zonaprop';
    
  ELSIF p_task_type = 'UPDATE' AND p_completed_subitems IS NOT NULL THEN
    -- Mark subitems as completed
    UPDATE task_subitems 
    SET is_completed = true 
    WHERE task_id = p_task_id AND field_name = ANY(p_completed_subitems);
  END IF;

  RETURN jsonb_build_object('success', true, 'message', 'Task completed successfully');
END;
$$;