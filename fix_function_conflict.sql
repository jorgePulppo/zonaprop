-- Fix conflicto de funciones zp_complete_task
-- Ejecutar en SQL Editor

-- 1. Eliminar todas las versiones existentes de la función
DROP FUNCTION IF EXISTS public.zp_complete_task(text, text, text, text[]);
DROP FUNCTION IF EXISTS public.zp_complete_task(uuid, text, text, text[]);

-- 2. Crear la función correcta con el tipo que usa la aplicación
-- Verificar primero qué tipo de ID usan las tasks
SELECT pg_typeof(id) as id_type FROM zp_sync.tasks LIMIT 1;

-- 3. Crear la función con tipo UUID (que es más probable)
CREATE OR REPLACE FUNCTION public.zp_complete_task(
  p_task_id uuid,
  p_task_type text,
  p_zonaprop_url text DEFAULT NULL,
  p_completed_subitems text[] DEFAULT NULL
)
RETURNS TABLE(
  success boolean,
  message text,
  task_id text,
  error text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  v_property_id uuid;
  v_task_exists boolean := false;
  v_affected_rows integer;
BEGIN
  -- Validate required parameters
  IF p_task_id IS NULL OR p_task_type IS NULL THEN
    RETURN QUERY SELECT false, 'Task ID and type are required'::text, p_task_id::text, 'Missing required parameters'::text;
    RETURN;
  END IF;

  -- Check if task exists and get property_id
  SELECT 
    property_id INTO v_property_id
  FROM tasks 
  WHERE id = p_task_id;

  -- Check if we found a task
  IF v_property_id IS NOT NULL THEN
    v_task_exists := true;
  END IF;

  IF NOT v_task_exists THEN
    RETURN QUERY SELECT false, 'Task not found'::text, p_task_id::text, 'Task does not exist'::text;
    RETURN;
  END IF;

  -- Update task status to DONE
  UPDATE tasks 
  SET 
    status = 'DONE',
    updated_at = NOW()
  WHERE id = p_task_id;

  GET DIAGNOSTICS v_affected_rows = ROW_COUNT;
  
  IF v_affected_rows = 0 THEN
    RETURN QUERY SELECT false, 'Failed to update task status'::text, p_task_id::text, 'Task update failed'::text;
    RETURN;
  END IF;

  -- Handle UPDATE tasks subitems
  IF p_task_type = 'UPDATE' AND p_completed_subitems IS NOT NULL THEN
    UPDATE task_subitems
    SET 
      is_completed = true,
      updated_at = NOW()
    WHERE task_id = p_task_id 
      AND field_name = ANY(p_completed_subitems);
  END IF;

  -- Return success
  RETURN QUERY SELECT true, 'Task completed successfully'::text, p_task_id::text, NULL::text;
  RETURN;

EXCEPTION
  WHEN OTHERS THEN
    RETURN QUERY SELECT false, 'Task completion failed'::text, p_task_id::text, SQLERRM::text;
    RETURN;
END;
$function$;