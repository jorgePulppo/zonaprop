-- Query más específica para finalizar solo tareas recientes o de cierto tipo

-- Opción 1: Finalizar solo tareas de las últimas 24 horas
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  completed_at = now(),
  updated_at = now()
WHERE status IN ('PENDING', 'IN_PROGRESS')
  AND created_at > now() - interval '24 hours';

-- Opción 2: Si quieres finalizar solo tareas UPDATE (las más comunes)
-- Descomenta las siguientes líneas:
/*
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  completed_at = now(),
  updated_at = now()
WHERE status IN ('PENDING', 'IN_PROGRESS')
  AND type = 'UPDATE';
*/

-- Opción 3: Si quieres finalizar tareas de un run_id específico
-- Descomenta y reemplaza con el run_id que quieras:
/*
UPDATE zp_sync.tasks 
SET 
  status = 'COMPLETED',
  completed_at = now(),
  updated_at = now()
WHERE status IN ('PENDING', 'IN_PROGRESS')
  AND metadata_json->>'run_id' = 'tu-run-id-aqui';
*/

-- Ver cuántas se finalizaron
SELECT 
  COUNT(*) as tasks_finalized,
  'Recent tasks finalized' as message
FROM zp_sync.tasks 
WHERE status = 'COMPLETED' 
  AND completed_at > now() - interval '1 minute';

-- Ver estado actual
SELECT 
  status,
  type,
  COUNT(*) as count,
  MIN(created_at) as oldest,
  MAX(created_at) as newest
FROM zp_sync.tasks 
GROUP BY status, type
ORDER BY status, type;