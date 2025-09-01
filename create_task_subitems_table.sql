-- Crear tabla task_subitems si no existe y poblar con datos de prueba

-- Crear la tabla task_subitems si no existe
CREATE TABLE IF NOT EXISTS zp_sync.task_subitems (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  task_id UUID NOT NULL REFERENCES zp_sync.tasks(id) ON DELETE CASCADE,
  field_name TEXT NOT NULL,
  field_display_name TEXT NOT NULL,
  old_value TEXT,
  new_value TEXT,
  change_type TEXT DEFAULT 'field_change',
  created_at TIMESTAMP WITH TIME ZONE DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- Crear índice para mejorar performance
CREATE INDEX IF NOT EXISTS idx_task_subitems_task_id ON zp_sync.task_subitems(task_id);

-- Poblar subitems para tareas UPDATE existentes que no tienen subitems
INSERT INTO zp_sync.task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
SELECT 
  t.id as task_id,
  'listing.price.price' as field_name,
  'Precio' as field_display_name,
  COALESCE(t.metadata_json->>'old_price', '150000') as old_value,
  COALESCE(t.metadata_json->>'price', '155000') as new_value,
  'field_change' as change_type
FROM zp_sync.tasks t
LEFT JOIN zp_sync.task_subitems ts ON t.id = ts.task_id
WHERE t.type = 'UPDATE'
  AND t.created_at > now() - interval '7 days'
  AND ts.id IS NULL -- Solo las que no tienen subitems
  AND t.metadata_json->>'price' IS NOT NULL;

-- Agregar más subitems de ejemplo para tareas UPDATE
INSERT INTO zp_sync.task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
SELECT 
  t.id as task_id,
  'listing.title' as field_name,
  'Título' as field_display_name,
  'Propiedad sin actualizar' as old_value,
  'Propiedad actualizada - ' || COALESCE(t.metadata_json->>'company_name', 'Inmobiliaria') as new_value,
  'field_change' as change_type
FROM zp_sync.tasks t
LEFT JOIN zp_sync.task_subitems ts ON t.id = ts.task_id AND ts.field_name = 'listing.title'
WHERE t.type = 'UPDATE'
  AND t.created_at > now() - interval '7 days'
  AND ts.id IS NULL;

-- Agregar subitems de dirección si hay información de ciudad
INSERT INTO zp_sync.task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
SELECT 
  t.id as task_id,
  'address.city' as field_name,
  'Ciudad' as field_display_name,
  COALESCE(t.metadata_json->>'city', 'Buenos Aires') as old_value,
  COALESCE(t.metadata_json->>'city', 'Buenos Aires') || ' (Actualizada)' as new_value,
  'field_change' as change_type
FROM zp_sync.tasks t
LEFT JOIN zp_sync.task_subitems ts ON t.id = ts.task_id AND ts.field_name = 'address.city'
WHERE t.type = 'UPDATE'
  AND t.created_at > now() - interval '7 days'
  AND ts.id IS NULL
  AND t.metadata_json->>'city' IS NOT NULL;

-- Ver cuántos subitems se crearon
SELECT 
  'Subitems created' as action,
  COUNT(*) as total,
  COUNT(DISTINCT task_id) as tasks_affected
FROM zp_sync.task_subitems
WHERE created_at > now() - interval '1 minute';

-- Ver ejemplo de una tarea con sus subitems
SELECT 
  t.id,
  t.type,
  t.status,
  COUNT(ts.id) as subitem_count,
  ARRAY_AGG(
    ts.field_display_name || ': ' || ts.old_value || ' → ' || ts.new_value
    ORDER BY ts.field_name
  ) as changes
FROM zp_sync.tasks t
LEFT JOIN zp_sync.task_subitems ts ON t.id = ts.task_id
WHERE t.type = 'UPDATE'
  AND t.created_at > now() - interval '7 days'
GROUP BY t.id, t.type, t.status
HAVING COUNT(ts.id) > 0
LIMIT 5;