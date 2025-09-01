-- Simple fix: just update the existing function with qualified column reference
DROP FUNCTION IF EXISTS public.zp_complete_task(text, text, text, text[]);

CREATE FUNCTION public.zp_complete_task(
  p_task_id text,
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
  v_property_id text;
  v_task_exists boolean;
  v_affected_rows integer;
BEGIN
  IF p_task_id IS NULL OR p_task_type IS NULL THEN
    RETURN QUERY SELECT false, 'Task ID and type are required'::text, p_task_id, 'Missing required parameters'::text;
    RETURN;
  END IF;

  SELECT property_id, true INTO v_property_id, v_task_exists FROM tasks WHERE id = p_task_id;

  IF NOT v_task_exists THEN
    RETURN QUERY SELECT false, 'Task not found'::text, p_task_id, 'Task does not exist'::text;
    RETURN;
  END IF;

  UPDATE tasks SET status = 'DONE', updated_at = NOW() WHERE id = p_task_id;
  GET DIAGNOSTICS v_affected_rows = ROW_COUNT;
  
  IF v_affected_rows = 0 THEN
    RETURN QUERY SELECT false, 'Failed to update task status'::text, p_task_id, 'Task update failed'::text;
    RETURN;
  END IF;

  IF p_task_type = 'UPDATE' AND p_completed_subitems IS NOT NULL THEN
    UPDATE task_subitems SET is_completed = true, updated_at = NOW() 
    WHERE task_subitems.task_id = p_task_id AND field_name = ANY(p_completed_subitems);
  END IF;

  RETURN QUERY SELECT true, 'Task completed successfully'::text, p_task_id, NULL::text;
  RETURN;

EXCEPTION
  WHEN OTHERS THEN
    RETURN QUERY SELECT false, 'Task completion failed'::text, p_task_id, SQLERRM::text;
    RETURN;
END;
$function$;