-- Actualizar función de estadísticas para medir performance del data entry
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
      'green', COUNT(*) FILTER (WHERE status = 'DONE' AND (updated_at - created_at) <= INTERVAL '2 hours'),
      'yellow', COUNT(*) FILTER (WHERE status = 'DONE' AND (updated_at - created_at) > INTERVAL '2 hours' AND (updated_at - created_at) <= INTERVAL '16 hours'),
      'red', COUNT(*) FILTER (WHERE status = 'DONE' AND (updated_at - created_at) > INTERVAL '16 hours')
    )
  ) INTO result
  FROM tasks;
  
  RETURN result;
END;
$$;