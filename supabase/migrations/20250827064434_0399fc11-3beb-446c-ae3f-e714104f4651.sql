-- Arreglar función zp_get_tasks - remover referencia a columna inexistente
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
  LEFT JOIN portal_links pl ON p.id = pl.property_id AND pl.portal_name = 'zonaprop'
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