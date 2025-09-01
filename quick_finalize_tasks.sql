-- Query super simple para finalizar tareas rápidamente

-- Finalizar TODAS las tareas que no estén completadas
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  updated_at = now()
WHERE status != 'COMPLETED';

-- Ver cuántas se actualizaron
SELECT 
  'Finalized' as action,
  COUNT(*) as total_tasks
FROM zp_sync.tasks 
WHERE status = 'COMPLETED' 
  AND updated_at > now() - interval '10 seconds';

-- Ver resumen por tipo
SELECT 
  type,
  status,
  COUNT(*) as count
FROM zp_sync.tasks 
GROUP BY type, status
ORDER BY type, status;