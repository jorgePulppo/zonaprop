-- Create sync_logs table if it doesn't exist
CREATE TABLE IF NOT EXISTS zp_sync.sync_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  status TEXT NOT NULL CHECK (status IN ('success', 'error', 'running', 'config_change')),
  sync_duration_ms INTEGER,
  total_properties_fetched INTEGER DEFAULT 0,
  new_properties INTEGER DEFAULT 0,
  updated_properties INTEGER DEFAULT 0,
  properties_with_changes INTEGER DEFAULT 0,
  error_message TEXT,
  sync_timestamp TIMESTAMP WITH TIME ZONE DEFAULT now(),
  notes TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- Add indexes for performance
CREATE INDEX IF NOT EXISTS idx_sync_logs_timestamp 
ON zp_sync.sync_logs(sync_timestamp DESC);

CREATE INDEX IF NOT EXISTS idx_sync_logs_status 
ON zp_sync.sync_logs(status);

-- Now update the sync schedule to run every minute

-- First, unschedule the existing 6-hour job (if exists)
DO $$
BEGIN
  -- Check if the job exists before trying to unschedule
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'automated-sync-every-6h') THEN
    PERFORM cron.unschedule('automated-sync-every-6h');
  END IF;
END $$;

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

-- Update or create the status function to check for the new job name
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

-- Add a function to check if sync should be skipped (to prevent overlapping runs)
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

-- Create a helper function to easily change the sync frequency in the future
CREATE OR REPLACE FUNCTION public.update_sync_frequency(p_cron_expression text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  job_count integer;
BEGIN
  -- Unschedule all existing sync jobs
  DELETE FROM cron.job WHERE jobname LIKE 'automated-sync%';
  
  -- Schedule new job with provided expression
  PERFORM cron.schedule(
    'automated-sync-custom',
    p_cron_expression,
    'SELECT net.http_post(' ||
      'url:=''https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler'', ' ||
      'headers:=''{\"Content-Type\": \"application/json\", \"Authorization\": \"Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4\"}''::jsonb, ' ||
      'body:=''{\"scheduled\": true, \"time\": \"'' || now() || ''\"}''::jsonb' ||
    ') as request_id;'
  );
  
  -- Log the change
  INSERT INTO zp_sync.sync_logs (
    status,
    sync_duration_ms,
    sync_timestamp,
    notes
  ) VALUES (
    'config_change',
    0,
    now(),
    'Sync frequency updated to: ' || p_cron_expression
  );
  
  RETURN 'Sync frequency updated to: ' || p_cron_expression;
END;
$$;

-- Show current sync schedule
SELECT 
  jobname as "Job Name",
  schedule as "Schedule",
  active as "Active",
  CASE 
    WHEN schedule = '* * * * *' THEN 'Every minute'
    WHEN schedule = '*/5 * * * *' THEN 'Every 5 minutes'
    WHEN schedule = '*/15 * * * *' THEN 'Every 15 minutes'
    WHEN schedule = '0 * * * *' THEN 'Every hour'
    WHEN schedule = '0 */6 * * *' THEN 'Every 6 hours'
    ELSE schedule
  END as "Frequency"
FROM cron.job 
WHERE jobname LIKE 'automated-sync%';

-- Usage notes:
-- To change frequency in the future, use:
-- SELECT update_sync_frequency('*/5 * * * *');   -- Every 5 minutes
-- SELECT update_sync_frequency('*/15 * * * *');  -- Every 15 minutes  
-- SELECT update_sync_frequency('0 * * * *');     -- Every hour
-- SELECT update_sync_frequency('0 */6 * * *');   -- Every 6 hours