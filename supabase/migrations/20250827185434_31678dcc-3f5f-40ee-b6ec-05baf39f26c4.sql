-- Drop and recreate the function with the new columns
DROP FUNCTION IF EXISTS public.zp_get_tasks_with_details(text,text,text,text);

CREATE OR REPLACE FUNCTION public.zp_get_tasks_with_details(
  p_type text DEFAULT NULL::text,
  p_status text DEFAULT NULL::text,
  p_city text DEFAULT NULL::text,
  p_search text DEFAULT NULL::text
)
RETURNS TABLE(
  id uuid,
  property_id uuid,
  type text,
  status text,
  priority_score integer,
  sla_deadline timestamptz,
  created_at timestamptz,
  updated_at timestamptz,
  metadata_json jsonb,
  property_title text,
  property_description text,
  property_address text,
  property_city text,
  property_price numeric,
  property_currency text,
  property_operation_type text,
  property_internal_id text,
  property_suites integer,
  property_bathrooms integer,
  property_surface numeric,
  portal_url text,
  data_json jsonb,
  subitems jsonb,
  watermark_images jsonb,
  videos jsonb,
  images jsonb,
  virtual_tour text
) AS $$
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
    COALESCE(pl.url, NULL) as portal_url,
    p.data_json,
    -- Subitems para UPDATE tasks
    COALESCE(
      (SELECT jsonb_agg(
        jsonb_build_object(
          'field_name', ts.field_name,
          'field_display_name', ts.field_display_name,
          'old_value', ts.old_value,
          'new_value', ts.new_value,
          'change_type', ts.change_type,
          'is_completed', ts.is_completed
        )
      )
      FROM task_subitems ts 
      WHERE ts.task_id = t.id),
      '[]'::jsonb
    ) as subitems,
    -- Imágenes con marca de agua (legacy desde data_json)
    COALESCE(p.data_json->'watermarkImages', '[]'::jsonb) as watermark_images,
    -- Videos desde data_json  
    COALESCE(p.data_json->'videos', '[]'::jsonb) as videos,
    -- Imágenes normalizadas desde tabla media
    COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'url', m.url,
            'media_type', m.media_type,
            'order_index', m.order_index,
            'is_blueprint_heuristic', m.is_blueprint_heuristic,
            'metadata', m.metadata_json
          )
          ORDER BY m.order_index ASC, m.created_at ASC
        )
        FROM media m 
        WHERE m.property_id = p.id AND (m.media_type = 'image' OR m.media_type IS NULL)
      ),
      '[]'::jsonb
    ) as images,
    -- Virtual tour
    (p.data_json->>'virtualTour') as virtual_tour
  FROM tasks t
  LEFT JOIN properties p ON t.property_id = p.id
  LEFT JOIN portal_links pl ON p.id = pl.property_id AND pl.portal_name = 'zonaprop' AND pl.is_active = true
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
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'zp_sync';