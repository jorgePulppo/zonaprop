-- Debug function to understand why no hash changes are detected
CREATE OR REPLACE FUNCTION public.debug_hash_changes(p_run_id UUID)
RETURNS TABLE(
  stage_count BIGINT,
  properties_count BIGINT,
  joined_count BIGINT,
  hash_different_count BIGINT,
  sample_external_id TEXT,
  sample_old_hash TEXT,
  sample_new_hash TEXT
) AS $$
BEGIN
  RETURN QUERY
  WITH stage_data AS (
    SELECT COUNT(*) as stage_cnt FROM zp_sync.stage_properties WHERE run_id = p_run_id
  ),
  properties_data AS (
    SELECT COUNT(*) as props_cnt FROM zp_sync.properties
  ),
  joined_data AS (
    SELECT 
      COUNT(*) as joined_cnt,
      COUNT(*) FILTER (WHERE p.hash_relevante IS DISTINCT FROM sp.hash_relevante) as hash_diff_cnt,
      (ARRAY_AGG(sp.external_id))[1] as sample_ext_id,
      (ARRAY_AGG(p.hash_relevante))[1] as sample_old,
      (ARRAY_AGG(sp.hash_relevante))[1] as sample_new
    FROM zp_sync.properties p
    JOIN zp_sync.stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
    WHERE sp.run_id = p_run_id
  )
  SELECT 
    s.stage_cnt,
    p.props_cnt,
    j.joined_cnt,
    j.hash_diff_cnt,
    j.sample_ext_id,
    LEFT(j.sample_old, 12),
    LEFT(j.sample_new, 12)
  FROM stage_data s, properties_data p, joined_data j;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;