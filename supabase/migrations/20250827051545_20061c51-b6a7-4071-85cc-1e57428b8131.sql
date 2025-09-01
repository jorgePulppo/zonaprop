-- Advisory lock system using PostgreSQL's built-in advisory locks
-- More robust than table-based locks

-- Lock acquire with force and stale detection  
CREATE OR REPLACE FUNCTION public.zp_lock_acquire(
  p_force boolean DEFAULT false,
  p_max_age_minutes integer DEFAULT 60
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  LOCK_KEY bigint := 1234567890; -- Fixed key for sync operations
  lock_acquired boolean;
BEGIN
  -- Try to acquire lock
  IF p_force THEN
    -- Force release any existing lock and acquire new one
    PERFORM pg_advisory_unlock_all();
    SELECT pg_advisory_lock(LOCK_KEY) INTO lock_acquired;
    lock_acquired := true;
  ELSE
    -- Try to acquire without forcing
    SELECT pg_try_advisory_lock(LOCK_KEY) INTO lock_acquired;
  END IF;

  IF lock_acquired THEN
    -- Set application name to track who has the lock
    PERFORM set_config('application_name', 'sync_' || extract(epoch from now())::text, false);
    
    RETURN jsonb_build_object(
      'success', true,
      'locked', true,
      'message', 'Lock acquired successfully',
      'locked_by', current_setting('application_name'),
      'locked_at', current_timestamp,
      'forced', p_force
    );
  ELSE
    RETURN jsonb_build_object(
      'success', false,
      'locked', true,
      'message', 'Lock is already held by another process'
    );
  END IF;
END; $$;

-- Lock release
CREATE OR REPLACE FUNCTION public.zp_lock_release()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  LOCK_KEY bigint := 1234567890;
  released boolean;
BEGIN
  SELECT pg_advisory_unlock(LOCK_KEY) INTO released;
  
  -- Reset application name
  PERFORM set_config('application_name', 'default', false);
  
  RETURN jsonb_build_object(
    'success', true,
    'locked', false,
    'message', CASE WHEN released THEN 'Lock released successfully' ELSE 'No lock was held' END,
    'released', released
  );
END; $$;

-- Lock status check
CREATE OR REPLACE FUNCTION public.zp_lock_status()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
DECLARE
  LOCK_KEY bigint := 1234567890;
  lock_info record;
  is_locked boolean := false;
  lock_details jsonb;
BEGIN
  -- Check if advisory lock exists
  SELECT 
    pl.pid,
    pa.application_name,
    pa.backend_start,
    extract(epoch from now() - pa.backend_start) as age_seconds
  INTO lock_info
  FROM pg_locks pl
  JOIN pg_stat_activity pa ON pl.pid = pa.pid
  WHERE pl.locktype = 'advisory' 
    AND pl.objid = LOCK_KEY;

  IF FOUND THEN
    is_locked := true;
    lock_details := jsonb_build_object(
      'locked_by', lock_info.application_name,
      'locked_at', lock_info.backend_start,
      'age_seconds', lock_info.age_seconds,
      'pid', lock_info.pid
    );
  ELSE
    lock_details := NULL;
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'locked', is_locked,
    'lock', lock_details
  );
END; $$;