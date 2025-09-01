-- Public RPC wrappers for zp_sync functions so supabase-js .rpc can call them

CREATE OR REPLACE FUNCTION public.zp_calculate_property_hash(property_data JSONB)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = zp_sync
AS $$
BEGIN
  RETURN zp_sync.calculate_property_hash(property_data);
END;
$$;

CREATE OR REPLACE FUNCTION public.zp_merge_staging_to_final(p_run_id UUID)
RETURNS TABLE(
  new_properties INTEGER,
  updated_properties INTEGER,
  unchanged_properties INTEGER,
  total_processed INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = zp_sync
AS $$
BEGIN
  RETURN QUERY SELECT * FROM zp_sync.merge_staging_to_final(p_run_id);
END;
$$;