-- Query para finalizar todas las tareas en curso y pendientes
-- Esto te permitirá probar con nuevos cambios sin conflictos

-- Actualizar tareas PENDING a COMPLETED
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  completed_at = now(),
  updated_at = now()
WHERE status = 'PENDING';

-- Actualizar tareas IN_PROGRESS a COMPLETED  
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  completed_at = now(),
  updated_at = now()
WHERE status = 'IN_PROGRESS';

-- Mostrar resumen de lo que se actualizó
SELECT 
  COUNT(*) as total_finalized,
  'Tasks finalized successfully' as message;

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
  'Finalized all pending and in-progress tasks to allow testing new changes',
  0,
  0,
  0,
  0
);

-- Opcional: Ver el estado actual de las tareas
SELECT 
  status,
  COUNT(*) as count,
  type
FROM zp_sync.tasks 
GROUP BY status, type
ORDER BY status, type;