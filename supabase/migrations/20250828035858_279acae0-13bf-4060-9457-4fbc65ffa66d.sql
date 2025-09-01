-- Create a secure RPC to fully reset zp_sync and related public tables
CREATE OR REPLACE FUNCTION public.zp_full_reset()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','zp_sync'
AS $$
DECLARE
  result jsonb := '{}'::jsonb;
BEGIN
  -- Unlock any advisory/sync locks
  BEGIN
    PERFORM public.zp_lock_release();
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;
  BEGIN
    UPDATE zp_sync.sync_lock SET is_locked = false, locked_at = NULL, locked_by = NULL;
  EXCEPTION WHEN undefined_table THEN
    -- ignore if table doesn't exist
  END;

  -- Truncate zp_sync tables in safe order
  BEGIN
    EXECUTE 'TRUNCATE TABLE IF EXISTS 
      zp_sync.task_subitems,
      zp_sync.tasks,
      zp_sync.portal_links,
      zp_sync.media,
      zp_sync.properties,
      zp_sync.stage_media,
      zp_sync.stage_properties
      RESTART IDENTITY CASCADE';
  EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Error truncating zp_sync tables: %', SQLERRM;
    RAISE;
  END;

  -- Clear public logs (non-critical)
  BEGIN
    EXECUTE 'TRUNCATE TABLE IF EXISTS public.sync_logs RESTART IDENTITY';
  EXCEPTION WHEN OTHERS THEN
    -- ignore
  END;

  result := jsonb_build_object(
    'success', true,
    'message', 'Reset completo de tablas en zp_sync y sync_logs',
    'reset_at', now()
  );
  RETURN result;
END;
$$;
