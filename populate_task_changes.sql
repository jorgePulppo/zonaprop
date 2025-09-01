-- Función para poblar cambios en tareas existentes basándose en los datos disponibles

-- Función para generar subitems basados en el metadata_json de las tareas
CREATE OR REPLACE FUNCTION zp_sync.populate_task_subitems_from_metadata()
RETURNS INTEGER AS $$
DECLARE
  task_record RECORD;
  subitems_created INTEGER := 0;
BEGIN
  -- Para cada tarea UPDATE sin subitems
  FOR task_record IN
    SELECT 
      t.id,
      t.property_id,
      t.metadata_json,
      p.external_id
    FROM zp_sync.tasks t
    LEFT JOIN zp_sync.properties p ON t.property_id = p.id
    LEFT JOIN zp_sync.task_subitems ts ON t.id = ts.task_id
    WHERE t.type = 'UPDATE'
      AND t.created_at > now() - interval '30 days'
      AND ts.id IS NULL
    GROUP BY t.id, t.property_id, t.metadata_json, p.external_id
    HAVING COUNT(ts.id) = 0
  LOOP
    -- Crear subitem para precio si existe en metadata
    IF task_record.metadata_json->>'price' IS NOT NULL THEN
      INSERT INTO zp_sync.task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
      VALUES (
        task_record.id,
        'listing.price.price',
        'Precio',
        COALESCE(task_record.metadata_json->>'old_price', 'No especificado'),
        task_record.metadata_json->>'price',
        'field_change'
      );
      subitems_created := subitems_created + 1;
    END IF;

    -- Crear subitem para moneda si existe
    IF task_record.metadata_json->>'currency' IS NOT NULL THEN
      INSERT INTO zp_sync.task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
      VALUES (
        task_record.id,
        'listing.price.currency',
        'Moneda',
        COALESCE(task_record.metadata_json->>'old_currency', task_record.metadata_json->>'currency'),
        task_record.metadata_json->>'currency',
        'field_change'
      );
      subitems_created := subitems_created + 1;
    END IF;

    -- Crear subitem para ciudad si existe
    IF task_record.metadata_json->>'city' IS NOT NULL THEN
      INSERT INTO zp_sync.task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
      VALUES (
        task_record.id,
        'address.city',
        'Ciudad',
        task_record.metadata_json->>'city',
        task_record.metadata_json->>'city',
        'field_change'
      );
      subitems_created := subitems_created + 1;
    END IF;

    -- Crear subitem genérico basado en el reason
    IF task_record.metadata_json->>'reason' IS NOT NULL THEN
      INSERT INTO zp_sync.task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
      VALUES (
        task_record.id,
        'general.change',
        'Cambio General',
        'Estado anterior',
        task_record.metadata_json->>'reason',
        'field_change'
      );
      subitems_created := subitems_created + 1;
    END IF;

    -- Si hay información de hash, crear un subitem
    IF task_record.metadata_json->>'old_hash' IS NOT NULL AND task_record.metadata_json->>'hash' IS NOT NULL THEN
      INSERT INTO zp_sync.task_subitems (task_id, field_name, field_display_name, old_value, new_value, change_type)
      VALUES (
        task_record.id,
        'data.hash',
        'Datos de Propiedad',
        'Hash: ' || LEFT(task_record.metadata_json->>'old_hash', 8) || '...',
        'Hash: ' || LEFT(task_record.metadata_json->>'hash', 8) || '... (Actualizado)',
        'field_change'
      );
      subitems_created := subitems_created + 1;
    END IF;
  END LOOP;

  RETURN subitems_created;
END;
$$ LANGUAGE plpgsql;

-- Ejecutar la función para poblar subitems
SELECT zp_sync.populate_task_subitems_from_metadata() as subitems_created;

-- Verificar el resultado
SELECT 
  t.id,
  t.type,
  t.status,
  t.created_at,
  COUNT(ts.id) as subitem_count,
  STRING_AGG(
    ts.field_display_name || ': ' || 
    CASE 
      WHEN LENGTH(ts.old_value) > 20 THEN LEFT(ts.old_value, 20) || '...'
      ELSE ts.old_value
    END || ' → ' || 
    CASE 
      WHEN LENGTH(ts.new_value) > 20 THEN LEFT(ts.new_value, 20) || '...'
      ELSE ts.new_value
    END,
    E'\n' ORDER BY ts.field_name
  ) as changes
FROM zp_sync.tasks t
LEFT JOIN zp_sync.task_subitems ts ON t.id = ts.task_id
WHERE t.type = 'UPDATE'
  AND t.created_at > now() - interval '7 days'
GROUP BY t.id, t.type, t.status, t.created_at
ORDER BY t.created_at DESC
LIMIT 10;

-- Log el proceso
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
  'Populated task subitems from metadata for existing UPDATE tasks',
  0,
  0,
  0,
  0
);