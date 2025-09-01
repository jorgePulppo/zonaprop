-- Create simple function to update task status only
CREATE OR REPLACE FUNCTION public.zp_update_task_status(p_task_id uuid, p_status text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
BEGIN
  UPDATE tasks 
  SET status = p_status, updated_at = NOW() 
  WHERE id = p_task_id;
  
  IF NOT FOUND THEN
    RETURN jsonb_build_object('success', false, 'error', 'Task not found');
  END IF;

  RETURN jsonb_build_object('success', true, 'message', 'Task status updated successfully');
END;
$function$