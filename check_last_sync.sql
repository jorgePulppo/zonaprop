-- Check when was the last sync
SELECT 
  sync_timestamp,
  status,
  notes,
  EXTRACT(EPOCH FROM (NOW() - sync_timestamp))/60 as minutes_ago
FROM zp_sync.sync_logs 
ORDER BY sync_timestamp DESC 
LIMIT 5;