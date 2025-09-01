-- Fix missing import functions by creating public wrappers

-- Create public wrapper for stage_properties_insert
CREATE OR REPLACE FUNCTION public.zp_stage_properties_insert(p_rows jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- Call the zp_sync schema function
  RETURN zp_sync.zp_stage_properties_insert(p_rows);
END;
$$;

-- Create public wrapper for stage_media_insert  
CREATE OR REPLACE FUNCTION public.zp_stage_media_insert(p_rows jsonb)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- Call the zp_sync schema function
  RETURN zp_sync.zp_stage_media_insert(p_rows);
END;
$$;

-- Grant permissions
GRANT EXECUTE ON FUNCTION public.zp_stage_properties_insert TO service_role;
GRANT EXECUTE ON FUNCTION public.zp_stage_media_insert TO service_role;