-- Query usando SUPERSEDED que sabemos que es un valor válido
-- porque ya vimos que existe en los errores anteriores

-- Marcar todas las tareas PENDING e IN_PROGRESS como SUPERSEDED
UPDATE zp_sync.tasks 
SET 
  status = 'SUPERSEDED',
  updated_at = now()
WHERE status IN ('PENDING', 'IN_PROGRESS');

-- Ver cuántas se actualizaron
SELECT 
  'Tasks marked as SUPERSEDED' as message,
  COUNT(*) as total
FROM zp_sync.tasks 
WHERE status = 'SUPERSEDED' 
  AND updated_at > now() - interval '10 seconds';

-- Ver estado final
SELECT 
  status,
  type,
  COUNT(*) as count,
  MAX(updated_at) as last_updated
FROM zp_sync.tasks 
GROUP BY status, type
ORDER BY status, count DESC;

-- Log el cambio
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes,
  total_properties_fetched,
  new_properties,
  updated_properties,
  properties_with_changes
) VALUES (
  'config_change',
  0,
  now(),
  'Marked all pending/in-progress tasks as SUPERSEDED to allow new task generation',
  0,
  0,
  0,
  0
);