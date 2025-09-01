-- Verificar si existen subitems para las tareas y por qué no se muestran

-- Ver si la tabla task_subitems existe y tiene datos
SELECT 
  COUNT(*) as total_subitems,
  COUNT(DISTINCT task_id) as tasks_with_subitems
FROM zp_sync.task_subitems;

-- Ver subitems para tareas recientes
SELECT 
  t.id as task_id,
  t.type,
  t.status,
  t.created_at,
  COUNT(ts.id) as subitem_count,
  STRING_AGG(ts.field_display_name || ': ' || ts.old_value || ' → ' || ts.new_value, '; ' ORDER BY ts.field_name) as changes
FROM zp_sync.tasks t
LEFT JOIN zp_sync.task_subitems ts ON t.id = ts.task_id
WHERE t.created_at > now() - interval '24 hours'
GROUP BY t.id, t.type, t.status, t.created_at
ORDER BY t.created_at DESC
LIMIT 10;

-- Ver estructura de la tabla task_subitems si existe
SELECT 
  column_name,
  data_type,
  is_nullable
FROM information_schema.columns
WHERE table_schema = 'zp_sync' 
  AND table_name = 'task_subitems'
ORDER BY ordinal_position;

-- Si no hay subitems, verificar si el campo metadata_json tiene la información
SELECT 
  id,
  type,
  status,
  metadata_json->>'changes_count' as changes_count,
  metadata_json->>'reason' as reason,
  metadata_json->>'old_hash' as old_hash,
  metadata_json->>'hash' as new_hash,
  created_at
FROM zp_sync.tasks
WHERE created_at > now() - interval '24 hours'
  AND type = 'UPDATE'
ORDER BY created_at DESC
LIMIT 5;