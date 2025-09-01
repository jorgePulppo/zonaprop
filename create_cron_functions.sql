-- Functions to manage the sync cron job

-- Function to unschedule existing sync job
CREATE OR REPLACE FUNCTION public.unschedule_sync_job()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- Try to unschedule the job, ignore errors if job doesn't exist
  BEGIN
    PERFORM cron.unschedule('pulppo_sync_every_minute');
    RETURN 'Job unscheduled successfully';
  EXCEPTION
    WHEN OTHERS THEN
      RETURN 'No existing job found or error: ' || SQLERRM;
  END;
END;
$$;

-- Function to schedule the sync job
CREATE OR REPLACE FUNCTION public.schedule_sync_job()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
  job_result bigint;
  sync_command text;
BEGIN
  -- Build the command string
  sync_command := 'SELECT net.http_post(
    url := ''https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler'',
    headers := ''{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3FsenlkeHdwd2ppcGN0emxqbiIsInJvbGUiOiJzZXJ2aWNlX3JvbGUiLCJpYXQiOjE3MjQ4NTU5MjcsImV4cCI6MjA0MDQzMTkyN30.r23YFx2ZT-KpLSaxeEwqXYE1YrQkGUmNaOuSUGGVNt0"}''::jsonb,
    body := ''{"action": "full_sync"}''::jsonb
  );';
  
  -- Schedule the cron job
  SELECT cron.schedule(
    'pulppo_sync_every_minute',
    '* * * * *',
    sync_command
  ) INTO job_result;
  
  RETURN 'Cron job scheduled with ID: ' || job_result::text;
EXCEPTION
  WHEN OTHERS THEN
    RETURN 'Failed to schedule job: ' || SQLERRM;
END;
$function$;

-- Function to get job status
CREATE OR REPLACE FUNCTION public.get_sync_job_status()
RETURNS TABLE(
  jobname text,
  schedule text,
  active boolean,
  jobid bigint
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  RETURN QUERY
  SELECT 
    j.jobname::text,
    j.schedule::text,
    j.active,
    j.jobid
  FROM cron.job j
  WHERE j.jobname = 'pulppo_sync_every_minute';
END;
$$;