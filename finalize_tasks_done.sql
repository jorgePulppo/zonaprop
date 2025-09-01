-- Query para finalizar tareas usando el status correcto: DONE
-- Los status válidos son: PENDING, IN_PROGRESS, ON_HOLD, DONE

-- Marcar todas las tareas PENDING e IN_PROGRESS como DONE
UPDATE zp_sync.tasks 
SET 
  status = 'DONE',
  updated_at = now()
WHERE status IN ('PENDING', 'IN_PROGRESS');

-- También finalizar las que están ON_HOLD si las hay
UPDATE zp_sync.tasks 
SET 
  status = 'DONE',
  updated_at = now()
WHERE status = 'ON_HOLD';

-- Ver cuántas se actualizaron
WITH updated_count AS (
  SELECT COUNT(*) as total 
  FROM zp_sync.tasks 
  WHERE status = 'DONE' 
    AND updated_at > now() - interval '30 seconds'
)
SELECT 
  total as tasks_finalized,
  'Tasks marked as DONE successfully' as message
FROM updated_count;

-- Ver estado final de las tareas
SELECT 
  status,
  type,
  COUNT(*) as count,
  CASE status
    WHEN 'DONE' THEN '✅ Finalizada'
    WHEN 'PENDING' THEN '⏳ Pendiente'
    WHEN 'IN_PROGRESS' THEN '🔄 En Progreso'
    WHEN 'ON_HOLD' THEN '⏸️ En Espera'
    ELSE status
  END as status_description
FROM zp_sync.tasks 
GROUP BY status, type
ORDER BY 
  CASE status
    WHEN 'PENDING' THEN 1
    WHEN 'IN_PROGRESS' THEN 2
    WHEN 'ON_HOLD' THEN 3
    WHEN 'DONE' THEN 4
    ELSE 5
  END,
  type;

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
  'Marked all pending/in-progress/on-hold tasks as DONE to allow new task generation',
  0,
  0,
  0,
  0
);