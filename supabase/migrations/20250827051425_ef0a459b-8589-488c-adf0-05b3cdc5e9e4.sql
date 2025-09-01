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
  current_lock_info jsonb;
BEGIN
  -- Try to get current lock info first
  SELECT jsonb_build_object(
    'locked_by', setting,
    'locked_at', current_timestamp - (extract(epoch from now() - pg_backend_start_time()))::int * interval '1 second'
  ) INTO current_lock_info
  FROM pg_settings 
  WHERE name = 'application_name' 
    AND EXISTS (
      SELECT 1 FROM pg_locks 
      WHERE locktype = 'advisory' 
        AND objid = LOCK_KEY 
        AND pid = pg_backend_pid()
    );

  -- Check for stale locks (older than max_age_minutes)
  IF current_lock_info IS NOT NULL AND NOT p_force THEN
    -- If lock exists and not forcing, check if it's stale
    IF extract(epoch from now() - (current_lock_info->>'locked_at')::timestamp) > (p_max_age_minutes * 60) THEN
      -- Lock is stale, we can force acquire
      p_force := true;
    END IF;
  END IF;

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
      'message', 'Lock is already held by another process',
      'current_lock', current_lock_info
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

-- Simple sync logging table for observability
CREATE TABLE IF NOT EXISTS public.sync_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  run_id uuid NOT NULL,
  started_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz,
  status text NOT NULL DEFAULT 'RUNNING', -- RUNNING, COMPLETED, FAILED
  operation_type text NOT NULL, -- dry_run, import, health_check
  total_fetched integer DEFAULT 0,
  total_processed integer DEFAULT 0,
  errors_count integer DEFAULT 0,
  config_json jsonb,
  metrics_json jsonb,
  error_message text,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Enable RLS on sync_logs (public read, system write)
ALTER TABLE public.sync_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Anyone can view sync logs" ON public.sync_logs
FOR SELECT USING (true);

CREATE POLICY "System can manage sync logs" ON public.sync_logs
FOR ALL USING (true);

-- Index for performance
CREATE INDEX IF NOT EXISTS idx_sync_logs_run_id ON public.sync_logs (run_id);
CREATE INDEX IF NOT EXISTS idx_sync_logs_started_at ON public.sync_logs (started_at DESC);