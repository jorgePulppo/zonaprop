-- Update sync schedule to run every 1 minute for real-time monitoring

-- First, unschedule the existing 6-hour job
SELECT cron.unschedule('automated-sync-every-6h');

-- Create new cron job that runs every minute
SELECT cron.schedule(
  'automated-sync-every-1min',
  '* * * * *', -- Every minute
  $$
  SELECT
    net.http_post(
        url:='https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
        headers:='{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4"}'::jsonb,
        body:='{"scheduled": true, "time": "' || now() || '"}'::jsonb
    ) as request_id;
  $$
);

-- Update the status function to check for the new job name
CREATE OR REPLACE FUNCTION public.get_sync_schedule_status()
RETURNS TABLE(
  jobid bigint,
  schedule text,
  command text,
  nodename text,
  nodeport integer,
  database text,
  username text,
  active boolean,
  jobname text
)
LANGUAGE sql
SECURITY DEFINER
AS $$
  SELECT 
    j.jobid,
    j.schedule,
    j.command,
    j.nodename,
    j.nodeport,
    j.database,
    j.username,
    j.active,
    j.jobname
  FROM cron.job j 
  WHERE j.jobname IN ('automated-sync-every-6h', 'automated-sync-every-1min')
  ORDER BY j.active DESC, j.jobid DESC
  LIMIT 1;
$$;

-- Add a function to prevent concurrent sync runs (important for 1-minute frequency)
CREATE OR REPLACE FUNCTION public.is_sync_running()
RETURNS boolean
LANGUAGE plpgsql
AS $$
DECLARE
  last_sync_time timestamp;
  min_interval interval := '50 seconds'; -- Allow some buffer time
BEGIN
  -- Check if there's a recent sync that started within the last 50 seconds
  SELECT MAX(sync_timestamp) INTO last_sync_time
  FROM zp_sync.sync_logs
  WHERE status IN ('running', 'success')
    AND sync_timestamp > now() - min_interval;
  
  RETURN last_sync_time IS NOT NULL;
END;
$$;

-- Optimize sync_scheduler function to skip if already running
CREATE OR REPLACE FUNCTION public.should_skip_sync()
RETURNS boolean
LANGUAGE plpgsql
AS $$
DECLARE
  is_locked boolean;
  last_run timestamp;
BEGIN
  -- Check if sync is locked
  SELECT is_locked INTO is_locked 
  FROM zp_sync.sync_lock 
  WHERE id = '00000000-0000-0000-0000-000000000001';
  
  IF is_locked THEN
    RETURN true; -- Skip if locked
  END IF;
  
  -- Check if a sync ran recently (within last 50 seconds)
  SELECT MAX(created_at) INTO last_run
  FROM zp_sync.sync_runs
  WHERE status IN ('completed', 'in_progress')
    AND created_at > now() - interval '50 seconds';
  
  RETURN last_run IS NOT NULL;
END;
$$;

-- Add index for faster sync_logs queries
CREATE INDEX IF NOT EXISTS idx_sync_logs_timestamp 
ON zp_sync.sync_logs(sync_timestamp DESC) 
WHERE status IN ('running', 'success');

-- Add index for faster sync_runs queries
CREATE INDEX IF NOT EXISTS idx_sync_runs_created_status 
ON zp_sync.sync_runs(created_at DESC) 
WHERE status IN ('completed', 'in_progress');

-- Log the schedule change
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes
) VALUES (
  'config_change',
  0,
  now(),
  'Sync schedule updated from every 6 hours to every 1 minute'
);

-- Important notice about the 1-minute frequency
COMMENT ON FUNCTION public.get_sync_schedule_status() IS 
'Returns the current sync schedule status. 
WARNING: Running sync every minute can be resource-intensive. 
Consider the following:
1. Each sync makes multiple API calls to Pulppo
2. Database operations can accumulate quickly
3. Monitor your Supabase usage and quotas
4. The should_skip_sync() function helps prevent overlapping runs';

-- Create a function to easily change the sync frequency
CREATE OR REPLACE FUNCTION public.update_sync_frequency(p_cron_expression text, p_job_name text DEFAULT 'automated-sync')
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  result text;
  command_text text;
BEGIN
  -- Unschedule all existing sync jobs
  DELETE FROM cron.job WHERE jobname LIKE 'automated-sync%';
  
  -- Build the command text
  command_text := 'SELECT net.http_post(' ||
    'url:=''https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler'', ' ||
    'headers:=''{\"Content-Type\": \"application/json\", \"Authorization\": \"Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4\"}''::jsonb, ' ||
    'body:=''{\"scheduled\": true, \"time\": \"'' || now() || ''\"}''::jsonb' ||
    ') as request_id;';
  
  -- Schedule new job with provided expression
  SELECT cron.schedule(
    p_job_name || '-custom',
    p_cron_expression,
    command_text
  ) INTO result;
  
  RETURN 'Sync frequency updated to: ' || p_cron_expression;
END;
$$;

-- Usage examples for update_sync_frequency:
-- SELECT update_sync_frequency('* * * * *');        -- Every minute
-- SELECT update_sync_frequency('*/5 * * * *');      -- Every 5 minutes  
-- SELECT update_sync_frequency('*/15 * * * *');     -- Every 15 minutes
-- SELECT update_sync_frequency('0 * * * *');        -- Every hour
-- SELECT update_sync_frequency('0 */6 * * *');      -- Every 6 hours (original)