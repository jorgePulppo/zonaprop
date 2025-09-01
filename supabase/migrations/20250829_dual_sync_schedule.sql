-- Configure dual sync schedule: lightweight every minute + full sync every hour

-- Remove existing sync jobs
DO $$
BEGIN
  -- Remove all existing automated sync jobs
  DELETE FROM cron.job WHERE jobname LIKE 'automated-sync%';
END $$;

-- Create lightweight sync every minute
SELECT cron.schedule(
  'automated-sync-lite-1min',
  '* * * * *', -- Every minute
  $$
  SELECT
    net.http_post(
        url:='https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler-lite',
        headers:='{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4"}'::jsonb,
        body:='{"scheduled": true, "type": "lightweight", "time": "' || now() || '"}'::jsonb
    ) as request_id;
  $$
);

-- Create full sync every hour (for large datasets and full processing)
SELECT cron.schedule(
  'automated-sync-full-1h',
  '0 * * * *', -- Every hour at minute 0
  $$
  SELECT
    net.http_post(
        url:='https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
        headers:='{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4"}'::jsonb,
        body:='{"scheduled": true, "type": "full", "time": "' || now() || '"}'::jsonb
    ) as request_id;
  $$
);

-- Update the status function to show both jobs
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
  jobname text,
  sync_type text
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
    j.jobname,
    CASE 
      WHEN j.jobname LIKE '%-lite-%' THEN 'Lightweight (every minute)'
      WHEN j.jobname LIKE '%-full-%' THEN 'Full sync (every hour)'
      ELSE 'Unknown'
    END as sync_type
  FROM cron.job j 
  WHERE j.jobname LIKE 'automated-sync%'
  ORDER BY 
    CASE WHEN j.jobname LIKE '%-lite-%' THEN 1 ELSE 2 END,
    j.active DESC, 
    j.jobid DESC;
$$;

-- Create a function to get sync schedule summary
CREATE OR REPLACE FUNCTION public.get_sync_schedule_summary()
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
AS $$
  SELECT jsonb_build_object(
    'lightweight_sync', jsonb_build_object(
      'frequency', 'Every minute',
      'description', 'Quick sync for small changes',
      'active', (SELECT active FROM cron.job WHERE jobname = 'automated-sync-lite-1min'),
      'schedule', '* * * * *'
    ),
    'full_sync', jsonb_build_object(
      'frequency', 'Every hour',
      'description', 'Complete sync with merge and tasks',
      'active', (SELECT active FROM cron.job WHERE jobname = 'automated-sync-full-1h'),
      'schedule', '0 * * * *'
    ),
    'strategy', 'Dual-tier synchronization'
  );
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
  'Updated to dual-tier sync: lightweight every minute + full every hour'
);

-- Show current schedule
SELECT 
  jobname as "Job Name",
  schedule as "Schedule", 
  active as "Active",
  CASE 
    WHEN jobname LIKE '%-lite-%' THEN 'Lightweight sync every minute'
    WHEN jobname LIKE '%-full-%' THEN 'Full sync every hour'
    ELSE 'Unknown type'
  END as "Description"
FROM cron.job 
WHERE jobname LIKE 'automated-sync%'
ORDER BY 
  CASE WHEN jobname LIKE '%-lite-%' THEN 1 ELSE 2 END;