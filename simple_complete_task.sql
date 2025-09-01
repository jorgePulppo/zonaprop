-- Simple task completion function without ambiguous references
CREATE OR REPLACE FUNCTION public.zp_complete_task_simple(
  task_id_param text,
  task_type_param text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- Update task status
  UPDATE zp_sync.tasks 
  SET status = 'DONE', updated_at = NOW() 
  WHERE id = task_id_param;

  -- Return success
  RETURN jsonb_build_object(
    'success', true,
    'message', 'Task completed successfully',
    'task_id', task_id_param
  );
EXCEPTION
  WHEN OTHERS THEN
    -- Return error
    RETURN jsonb_build_object(
      'success', false,
      'error', SQLERRM,
      'task_id', task_id_param
    );
END;
$$;