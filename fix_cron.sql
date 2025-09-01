-- Fix cron job execution
-- Remove existing job
SELECT cron.unschedule('automated-sync-full-1min') WHERE EXISTS (
  SELECT 1 FROM cron.job WHERE jobname = 'automated-sync-full-1min'
);

-- Create new working cron job with a simpler approach
SELECT cron.schedule(
  'sync-every-minute-fixed',
  '* * * * *',
  $$
  SELECT net.http_post(
    url := 'https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
    headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4"}'::jsonb,
    body := '{"scheduled": true, "cron_version": "fixed"}'::jsonb
  );
  $$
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
  'Fixed cron job execution - created sync-every-minute-fixed'
);