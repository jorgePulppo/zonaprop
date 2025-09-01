-- Check recent sync activity and cron job status
SELECT 
  sync_timestamp,
  status,
  sync_duration_ms,
  notes,
  total_properties_fetched,
  new_properties,
  updated_properties,
  properties_with_changes
FROM zp_sync.sync_logs 
ORDER BY sync_timestamp DESC 
LIMIT 10;

-- Check if cron jobs are active
SELECT 
  jobname,
  schedule,
  command,
  nodename,
  nodeport,
  database,
  username,
  active,
  jobid
FROM cron.job
WHERE jobname LIKE '%sync%' OR command LIKE '%sync%';

-- Check current time and last sync
SELECT 
  NOW() as current_time,
  MAX(sync_timestamp) as last_sync,
  EXTRACT(EPOCH FROM (NOW() - MAX(sync_timestamp)))/60 as minutes_since_last_sync
FROM zp_sync.sync_logs;