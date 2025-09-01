-- Actualizar función zp_get_tasks_with_details para incluir información de video fallback
DROP FUNCTION IF EXISTS public.zp_get_tasks_with_details(text,text,text,text);

CREATE OR REPLACE FUNCTION public.zp_get_tasks_with_details(p_type text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_city text DEFAULT NULL::text, p_search text DEFAULT NULL::text)
 RETURNS TABLE(id uuid, property_id uuid, type text, status text, priority_score integer, sla_deadline timestamp with time zone, created_at timestamp with time zone, updated_at timestamp with time zone, metadata_json jsonb, property_title text, property_description text, property_address text, property_city text, property_price numeric, property_currency text, property_operation_type text, property_internal_id text, property_external_id text, property_suites integer, property_bathrooms integer, property_surface numeric, property_roofed_surface numeric, property_semiroofed_surface numeric, property_unroofed_surface numeric, property_toilettes integer, property_spaces integer, property_parkings integer, property_year_build integer, property_condition text, property_orientation text, expenses numeric, expenses_included boolean, address_street text, address_apartment text, address_floor text, address_public_street text, address_is_rounded boolean, neighborhood text, province text, country text, postal_code text, publish_on_portals boolean, status_last text, finished_at timestamp with time zone, agent_email text, pulppo_created_at timestamp with time zone, pulppo_updated_at timestamp with time zone, portal_url text, data_json jsonb, subitems jsonb, watermark_images jsonb, videos jsonb, video_fallback_url text, video_fallback_available boolean, images jsonb, virtual_tour text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'zp_sync'
AS $function$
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
    p.external_id as property_external_id,
    -- Core metrics
    p.suites as property_suites,
    p.bathrooms as property_bathrooms,
    COALESCE(p.total_surface, p.roofed_surface) as property_surface,
    p.roofed_surface as property_roofed_surface,
    p.semiroofed_surface as property_semiroofed_surface,
    p.unroofed_surface as property_unroofed_surface,
    p.toilettes as property_toilettes,
    p.spaces as property_spaces,
    p.parkings as property_parkings,
    p.year_build as property_year_build,
    p.condition as property_condition,
    p.orientation as property_orientation,
    -- Commercial fields
    p.expenses as expenses,
    p.expenses_included as expenses_included,
    -- Address
    p.address_street,
    p.address_apartment,
    p.address_floor,
    p.address_public_street,
    p.address_is_rounded,
    p.neighborhood,
    p.province,
    p.country,
    p.postal_code,
    -- Management/status
    p.publish_on_portals,
    p.status_last,
    p.finished_at,
    p.agent_email,
    p.pulppo_created_at,
    p.pulppo_updated_at,
    -- Portal URL placeholder (no portal_links table yet)
    NULL::text as portal_url,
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
    -- Videos desde data_json (legacy) y tabla media
    COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'url', m.url,
            'media_type', m.media_type,
            'order_index', m.order_index,
            'is_fallback', COALESCE((m.metadata_json->>'is_fallback')::boolean, false),
            'video_source', COALESCE(m.metadata_json->>'video_source', 'unknown'),
            'metadata', m.metadata_json
          )
          ORDER BY 
            CASE WHEN COALESCE((m.metadata_json->>'is_fallback')::boolean, false) THEN 1 ELSE 0 END,
            m.order_index ASC, 
            m.created_at ASC
        )
        FROM media m 
        WHERE m.property_id = p.id AND m.media_type = 'video'
      ),
      COALESCE(p.data_json->'videos', '[]'::jsonb)
    ) as videos,
    -- Video fallback URL - primer video fallback encontrado
    (
      SELECT m.url
      FROM media m 
      WHERE m.property_id = p.id 
        AND m.media_type = 'video' 
        AND COALESCE((m.metadata_json->>'is_fallback')::boolean, false) = true
      ORDER BY m.order_index ASC, m.created_at ASC
      LIMIT 1
    ) as video_fallback_url,
    -- Video fallback disponible - si existe al menos uno
    EXISTS(
      SELECT 1 
      FROM media m 
      WHERE m.property_id = p.id 
        AND m.media_type = 'video' 
        AND COALESCE((m.metadata_json->>'is_fallback')::boolean, false) = true
    ) as video_fallback_available,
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
$function$;