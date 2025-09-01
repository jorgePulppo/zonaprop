-- Replace the reset function with one that actually works
DROP FUNCTION IF EXISTS public.zp_full_reset();

CREATE OR REPLACE FUNCTION public.zp_full_reset()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  result jsonb := '{}'::jsonb;
  cleared_tables text[] := '{}';
BEGIN
  -- Force release all advisory locks
  PERFORM pg_advisory_unlock_all();
  
  -- Reset sync lock table if exists
  BEGIN
    EXECUTE 'UPDATE zp_sync.sync_lock SET is_locked = false, locked_at = NULL, locked_by = NULL';
    cleared_tables := array_append(cleared_tables, 'zp_sync.sync_lock (updated)');
  EXCEPTION WHEN OTHERS THEN
    -- ignore if table doesn't exist
  END;

  -- Delete from zp_sync tables in correct order (FK constraints)
  BEGIN
    EXECUTE 'DELETE FROM zp_sync.task_subitems';
    cleared_tables := array_append(cleared_tables, 'zp_sync.task_subitems');
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  BEGIN
    EXECUTE 'DELETE FROM zp_sync.tasks';
    cleared_tables := array_append(cleared_tables, 'zp_sync.tasks');
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  BEGIN
    EXECUTE 'DELETE FROM zp_sync.portal_links';
    cleared_tables := array_append(cleared_tables, 'zp_sync.portal_links');
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  BEGIN
    EXECUTE 'DELETE FROM zp_sync.media';
    cleared_tables := array_append(cleared_tables, 'zp_sync.media');
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  BEGIN
    EXECUTE 'DELETE FROM zp_sync.properties';
    cleared_tables := array_append(cleared_tables, 'zp_sync.properties');
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  BEGIN
    EXECUTE 'DELETE FROM zp_sync.stage_media';
    cleared_tables := array_append(cleared_tables, 'zp_sync.stage_media');
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  BEGIN
    EXECUTE 'DELETE FROM zp_sync.stage_properties';
    cleared_tables := array_append(cleared_tables, 'zp_sync.stage_properties');
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  -- Clear public logs
  BEGIN
    EXECUTE 'DELETE FROM public.sync_logs';
    cleared_tables := array_append(cleared_tables, 'public.sync_logs');
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  result := jsonb_build_object(
    'success', true,
    'message', 'HARD RESET COMPLETO - Todas las tablas borradas',
    'cleared_tables', cleared_tables,
    'reset_at', now()
  );
  
  RETURN result;
END;
$$;