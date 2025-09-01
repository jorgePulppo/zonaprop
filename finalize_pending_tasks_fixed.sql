-- Query para finalizar todas las tareas en curso y pendientes (FIXED)
-- Usa solo columnas que existen en la tabla tasks

-- Actualizar tareas PENDING a COMPLETED
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  updated_at = now()
WHERE status = 'PENDING';

-- Actualizar tareas IN_PROGRESS a COMPLETED  
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  updated_at = now()
WHERE status = 'IN_PROGRESS';

-- Si existe SUPERSEDED, también finalizarlas
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  updated_at = now()
WHERE status = 'SUPERSEDED';

-- Mostrar resumen de lo que se actualizó
WITH updated_tasks AS (
  SELECT COUNT(*) as total 
  FROM zp_sync.tasks 
  WHERE status = 'COMPLETED' 
    AND updated_at > now() - interval '1 minute'
)
SELECT 
  total as tasks_finalized,
  'Tasks finalized successfully' as message
FROM updated_tasks;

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
  'Finalized all pending, in-progress and superseded tasks to allow testing new changes',
  0,
  0,
  0,
  0
);

-- Ver el estado actual de las tareas
SELECT 
  status,
  type,
  COUNT(*) as count,
  MIN(created_at) as oldest_task,
  MAX(created_at) as newest_task
FROM zp_sync.tasks 
GROUP BY status, type
ORDER BY status DESC, count DESC;