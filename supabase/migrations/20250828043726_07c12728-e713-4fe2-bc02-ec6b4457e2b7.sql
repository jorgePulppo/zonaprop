-- 1) Reset robusto en DB (TRUNCATE/DELETE) y conteos
CREATE OR REPLACE FUNCTION public.zp_full_reset()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  cleared_tables text[] := '{}';
BEGIN
  -- Liberar locks asesorios
  PERFORM pg_advisory_unlock_all();

  -- Reset de tabla de lock si existe
  BEGIN
    EXECUTE 'UPDATE zp_sync.sync_lock SET is_locked = false, locked_at = NULL, locked_by = NULL';
    cleared_tables := array_append(cleared_tables, 'zp_sync.sync_lock (updated)');
  EXCEPTION WHEN OTHERS THEN
    -- ignorar si no existe
  END;

  -- Intentar TRUNCATE con CASCADE (más rápido y seguro con FKs)
  BEGIN
    EXECUTE 'TRUNCATE TABLE 
      zp_sync.task_subitems, 
      zp_sync.tasks, 
      zp_sync.portal_links, 
      zp_sync.media, 
      zp_sync.properties, 
      zp_sync.stage_media, 
      zp_sync.stage_properties 
      RESTART IDENTITY CASCADE';
    cleared_tables := array_append(cleared_tables, 'zp_sync.task_subitems');
    cleared_tables := array_append(cleared_tables, 'zp_sync.tasks');
    cleared_tables := array_append(cleared_tables, 'zp_sync.portal_links');
    cleared_tables := array_append(cleared_tables, 'zp_sync.media');
    cleared_tables := array_append(cleared_tables, 'zp_sync.properties');
    cleared_tables := array_append(cleared_tables, 'zp_sync.stage_media');
    cleared_tables := array_append(cleared_tables, 'zp_sync.stage_properties');
  EXCEPTION WHEN OTHERS THEN
    -- Fallback a DELETE si TRUNCATE falla
    BEGIN
      EXECUTE 'DELETE FROM zp_sync.task_subitems';
      EXECUTE 'DELETE FROM zp_sync.tasks';
      EXECUTE 'DELETE FROM zp_sync.portal_links';
      EXECUTE 'DELETE FROM zp_sync.media';
      EXECUTE 'DELETE FROM zp_sync.properties';
      EXECUTE 'DELETE FROM zp_sync.stage_media';
      EXECUTE 'DELETE FROM zp_sync.stage_properties';
    EXCEPTION WHEN OTHERS THEN
      -- ignorar
    END;
  END;

  -- Limpiar logs públicos (best-effort)
  BEGIN
    EXECUTE 'DELETE FROM public.sync_logs';
    cleared_tables := array_append(cleared_tables, 'public.sync_logs');
  EXCEPTION WHEN OTHERS THEN
    -- ignorar
  END;

  RETURN jsonb_build_object(
    'success', true,
    'message', 'HARD RESET COMPLETO',
    'cleared_tables', cleared_tables,
    'reset_at', now()
  );
END;
$function$;

-- 2) Función de verificación de conteos luego del reset
CREATE OR REPLACE FUNCTION public.zp_get_reset_counts()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v jsonb;
BEGIN
  v := jsonb_build_object(
    'zp_sync.tasks',          COALESCE((SELECT COUNT(*) FROM zp_sync.tasks),0),
    'zp_sync.properties',     COALESCE((SELECT COUNT(*) FROM zp_sync.properties),0),
    'zp_sync.stage_properties', COALESCE((SELECT COUNT(*) FROM zp_sync.stage_properties),0),
    'zp_sync.stage_media',    COALESCE((SELECT COUNT(*) FROM zp_sync.stage_media),0),
    'zp_sync.media',          COALESCE((SELECT COUNT(*) FROM zp_sync.media),0),
    'zp_sync.portal_links',   COALESCE((SELECT COUNT(*) FROM zp_sync.portal_links),0),
    'zp_sync.task_subitems',  COALESCE((SELECT COUNT(*) FROM zp_sync.task_subitems),0),
    'public.sync_logs',       COALESCE((SELECT COUNT(*) FROM public.sync_logs),0)
  );
  RETURN v;
END;
$function$;

-- 3) Opción alternativa: pasar todo a DONE
CREATE OR REPLACE FUNCTION public.zp_mark_all_tasks_done()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  updated_tasks int := 0;
  updated_subitems int := 0;
BEGIN
  UPDATE tasks 
  SET status = 'DONE', updated_at = now()
  WHERE status IS DISTINCT FROM 'DONE';
  GET DIAGNOSTICS updated_tasks = ROW_COUNT;

  UPDATE task_subitems 
  SET is_completed = true
  WHERE task_id IN (SELECT id FROM tasks);
  GET DIAGNOSTICS updated_subitems = ROW_COUNT;

  RETURN jsonb_build_object(
    'success', true,
    'updated_tasks', updated_tasks,
    'updated_subitems', updated_subitems,
    'completed_at', now()
  );
END;
$function$;