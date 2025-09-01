-- Remove lite sync - use full sync every minute for maximum task generation

-- Apply the task generation improvements first
-- (The previous migration needs to be applied)

-- Remove lite sync job
SELECT cron.unschedule('automated-sync-lite-1min') WHERE EXISTS (
  SELECT 1 FROM cron.job WHERE jobname = 'automated-sync-lite-1min'
);

-- Remove full sync hourly job  
SELECT cron.unschedule('automated-sync-full-1h') WHERE EXISTS (
  SELECT 1 FROM cron.job WHERE jobname = 'automated-sync-full-1h'
);

-- Create FULL sync every minute (no lite version)
SELECT cron.schedule(
  'automated-sync-full-1min',
  '* * * * *', -- Every minute
  $$
  SELECT
    net.http_post(
        url:='https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
        headers:='{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4"}'::jsonb,
        body:='{"scheduled": true, "type": "full_every_minute", "time": "' || now() || '"}'::jsonb
    ) as request_id;
  $$
);

-- Update status function
DROP FUNCTION IF EXISTS public.get_sync_schedule_status();

CREATE FUNCTION public.get_sync_schedule_status()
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
    'Full sync every minute (optimized)' as sync_type
  FROM cron.job j 
  WHERE j.jobname = 'automated-sync-full-1min'
  ORDER BY j.active DESC, j.jobid DESC;
$$;

-- Update summary function
CREATE OR REPLACE FUNCTION public.get_sync_schedule_summary()
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
AS $$
  SELECT jsonb_build_object(
    'sync_mode', 'Full sync every minute',
    'description', 'Complete synchronization with task generation every minute',
    'active', COALESCE((SELECT active FROM cron.job WHERE jobname = 'automated-sync-full-1min'), false),
    'schedule', '* * * * *',
    'strategy', 'Always full sync for maximum responsiveness',
    'features', json_build_array(
      'Property import',
      'Data merge with optimization', 
      'Task generation for all changes',
      'No skipping of datasets',
      'Complete processing every minute'
    )
  );
$$;

-- Update frequency change function to always use full sync
CREATE OR REPLACE FUNCTION public.update_sync_frequency(p_cron_expression text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- Unschedule existing full sync job
  PERFORM cron.unschedule('automated-sync-full-1min') WHERE EXISTS (
    SELECT 1 FROM cron.job WHERE jobname = 'automated-sync-full-1min'
  );
  
  -- Create new schedule with provided expression using full scheduler
  PERFORM cron.schedule(
    'automated-sync-full-custom',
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
    'Sync frequency changed to custom: ' || p_cron_expression || ' (always full sync)'
  );
  
  RETURN 'Sync frequency updated to: ' || p_cron_expression || ' (always full sync with task generation)';
END;
$$;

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
  'Removed lite sync - now using full sync every minute for maximum task generation'
);

-- Show current schedule
SELECT 
  jobname as "Job Name",
  schedule as "Schedule", 
  active as "Active",
  'Full sync every minute with complete task generation' as "Description"
FROM cron.job 
WHERE jobname = 'automated-sync-full-1min';