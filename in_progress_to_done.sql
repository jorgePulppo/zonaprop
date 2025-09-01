-- Query simple para pasar solo las tareas IN_PROGRESS a DONE

-- Actualizar solo las IN_PROGRESS a DONE
UPDATE zp_sync.tasks 
SET 
  status = 'DONE',
  updated_at = now()
WHERE status = 'IN_PROGRESS';

-- Ver cuántas se actualizaron
SELECT 
  COUNT(*) as tasks_completed,
  'IN_PROGRESS tasks marked as DONE' as message
FROM zp_sync.tasks 
WHERE status = 'DONE' 
  AND updated_at > now() - interval '10 seconds';

-- Ver resumen del estado actual
SELECT 
  status,
  COUNT(*) as count
FROM zp_sync.tasks 
GROUP BY status
ORDER BY status;