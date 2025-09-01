-- Update the original zp_generate_tasks to use the new logic

-- Replace the original function to use the force-new logic
CREATE OR REPLACE FUNCTION public.zp_generate_tasks(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result RECORD;
BEGIN
  RAISE NOTICE 'Generating tasks with force-new logic for run_id: %', p_run_id;
  
  -- Use the new always-create logic
  SELECT * INTO result FROM zp_sync.generate_tasks_for_changes_always_new(p_run_id);
  
  RETURN jsonb_build_object(
    'success', true,
    'tasks_created', result.tasks_created,
    'tasks_merged', result.tasks_updated, -- Keep compatibility
    'breakdown', jsonb_build_object(
      'publish', result.publish_tasks,
      'unpublish', result.unpublish_tasks, 
      'update', result.update_tasks
    ),
    'summary', result.summary,
    'method', 'force_new_tasks_via_original_function'
  );
END;
$$;

-- Log the update
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes
) VALUES (
  'config_change',
  0,
  now(),
  'Updated zp_generate_tasks to use force-new task generation logic'
);

COMMENT ON FUNCTION public.zp_generate_tasks IS 'Updated to always create new tasks for property changes (supersedes old tasks)';