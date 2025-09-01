-- Check what cron jobs currently exist
SELECT 
  jobname,
  schedule,
  command,
  active,
  jobid
FROM cron.job;

-- Create a new cron job for every minute sync
SELECT cron.schedule(
  'pulppo_sync_every_minute',
  '* * * * *',
  $$SELECT net.http_post(
    url := 'https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
    headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3FsenlkeHdwd2ppcGN0emxqbiIsInJvbGUiOiJzZXJ2aWNlX3JvbGUiLCJpYXQiOjE3MjQ4NTU5MjcsImV4cCI6MjA0MDQzMTkyN30.r23YFx2ZT-KpLSaxeEwqXYE1YrQkGUmNaOuSUGGVNt0"}'::jsonb,
    body := '{"action": "full_sync"}'::jsonb
  );$$
);

-- Verify the new job
SELECT 
  jobname,
  schedule,
  command,
  active,
  jobid
FROM cron.job
WHERE jobname = 'pulppo_sync_every_minute';

-- Test it immediately
SELECT net.http_post(
  url := 'https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
  headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3FsenlkeHdwd2ppcGN0emxqbiIsInJvbGUiOiJzZXJ2aWNlX3JvbGUiLCJpYXQiOjE3MjQ4NTU5MjcsImV4cCI6MjA0MDQzMTkyN30.r23YFx2ZT-KpLSaxeEwqXYE1YrQkGUmNaOuSUGGVNt0"}'::jsonb,
  body := '{"action": "full_sync"}'::jsonb
) as test_sync_result;