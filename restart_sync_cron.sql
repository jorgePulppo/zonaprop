-- Check current cron jobs
SELECT 
  jobname,
  schedule,
  command,
  active,
  jobid
FROM cron.job
WHERE jobname LIKE '%sync%' OR command LIKE '%sync%';

-- Delete any existing sync jobs
SELECT cron.unschedule('pulppo_sync_every_minute');

-- Recreate the cron job
SELECT cron.schedule(
  'pulppo_sync_every_minute',
  '* * * * *',
  $$SELECT net.http_post(
    url := 'https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
    headers := '{"Content-Type": "application/json", "Authorization": "Bearer ' || current_setting('app.supabase_service_role_key') || '"}'::jsonb,
    body := '{"action": "full_sync"}'::jsonb
  );$$
);

-- Verify the job was created
SELECT 
  jobname,
  schedule,
  command,
  active,
  jobid
FROM cron.job
WHERE jobname = 'pulppo_sync_every_minute';