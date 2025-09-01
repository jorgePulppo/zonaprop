-- Debug why tasks aren't being generated
-- Create a debug function to see what properties should generate tasks

CREATE OR REPLACE FUNCTION public.debug_task_generation(p_run_id UUID)
RETURNS TABLE(
  external_id TEXT,
  hash_changed BOOLEAN,
  publish_on_portals BOOLEAN, 
  status_last TEXT,
  finished_at TIMESTAMP,
  is_currently_published BOOLEAN,
  should_publish BOOLEAN,
  should_unpublish BOOLEAN,
  should_update BOOLEAN,
  reason TEXT
) AS $$
BEGIN
  RETURN QUERY
  SELECT 
    p.external_id,
    (p.hash_relevante IS DISTINCT FROM sp.hash_relevante) as hash_changed,
    (sp.data_json #>> '{listing,publishOnPortals}')::boolean as publish_on_portals,
    sp.data_json #>> '{status,last}' as status_last,
    (sp.data_json #>> '{finishedAt}')::timestamp as finished_at,
    -- Check if currently published
    EXISTS(
      SELECT 1 FROM portal_links pl 
      WHERE pl.property_id = p.id 
        AND pl.portal_name = 'zonaprop' 
        AND pl.is_active = true
    ) as is_currently_published,
    -- Should publish logic
    (
      (sp.data_json #>> '{listing,publishOnPortals}')::boolean = true
      AND sp.data_json #>> '{status,last}' NOT IN ('cancelled', 'completed')
      AND sp.data_json #>> '{finishedAt}' IS NULL
      AND NOT EXISTS(
        SELECT 1 FROM portal_links pl 
        WHERE pl.property_id = p.id 
          AND pl.portal_name = 'zonaprop' 
          AND pl.is_active = true
      )
    ) as should_publish,
    -- Should unpublish logic  
    (
      EXISTS(
        SELECT 1 FROM portal_links pl 
        WHERE pl.property_id = p.id 
          AND pl.portal_name = 'zonaprop' 
          AND pl.is_active = true
      )
      AND (
        (sp.data_json #>> '{listing,publishOnPortals}')::boolean = false
        OR sp.data_json #>> '{status,last}' IN ('cancelled', 'completed')
        OR sp.data_json #>> '{finishedAt}' IS NOT NULL
      )
    ) as should_unpublish,
    -- Should update logic
    (
      EXISTS(
        SELECT 1 FROM portal_links pl 
        WHERE pl.property_id = p.id 
          AND pl.portal_name = 'zonaprop' 
          AND pl.is_active = true
      )
      AND (sp.data_json #>> '{listing,publishOnPortals}')::boolean = true
      AND sp.data_json #>> '{status,last}' NOT IN ('cancelled', 'completed')
      AND sp.data_json #>> '{finishedAt}' IS NULL
    ) as should_update,
    -- Reason why no task
    CASE 
      WHEN p.hash_relevante IS NOT DISTINCT FROM sp.hash_relevante THEN 'No hash change'
      WHEN NOT EXISTS(SELECT 1 FROM portal_links pl WHERE pl.property_id = p.id AND pl.portal_name = 'zonaprop' AND pl.is_active = true) 
           AND (sp.data_json #>> '{listing,publishOnPortals}')::boolean = false THEN 'Not published and publishOnPortals=false'
      WHEN sp.data_json #>> '{status,last}' IN ('cancelled', 'completed') THEN 'Status is cancelled/completed'  
      WHEN sp.data_json #>> '{finishedAt}' IS NOT NULL THEN 'Property is finished'
      WHEN (sp.data_json #>> '{listing,publishOnPortals}')::boolean IS NULL THEN 'publishOnPortals is null'
      ELSE 'Should generate task - check logic'
    END as reason
  FROM zp_sync.properties p
  JOIN zp_sync.stage_properties sp ON p.external_id = sp.external_id AND p.source = sp.source
  WHERE sp.run_id = p_run_id
    AND p.hash_relevante IS DISTINCT FROM sp.hash_relevante -- Only changed properties
  LIMIT 20;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;