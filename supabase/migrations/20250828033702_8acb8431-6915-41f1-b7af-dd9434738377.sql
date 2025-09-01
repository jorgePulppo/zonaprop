-- Function to get latest run_id from staging for testing purposes
CREATE OR REPLACE FUNCTION public.zp_get_latest_run_id()
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  latest_run_id uuid;
BEGIN
  SELECT run_id INTO latest_run_id
  FROM stage_properties 
  ORDER BY created_at DESC 
  LIMIT 1;
  
  RETURN latest_run_id;
END;
$function$