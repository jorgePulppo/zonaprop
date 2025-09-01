-- Force generate PUBLISH tasks for the first import (run_id: 7d565ddb-5724-44ed-827f-f14afcc229f3)
-- This is a one-time manual execution to create tasks for the 1772 imported properties

INSERT INTO zp_sync.tasks (
  property_id,
  type,
  status,
  priority_score,
  sla_deadline,
  metadata_json,
  created_at,
  updated_at
)
SELECT 
  p.id as property_id,
  'PUBLISH' as type,
  'PENDING' as status,
  5 as priority_score, -- Medium priority
  (now() + interval '4 hours') as sla_deadline, -- 4 hour SLA for PUBLISH tasks
  jsonb_build_object(
    'run_id', '7d565ddb-5724-44ed-827f-f14afcc229f3',
    'force_generated', true,
    'generation_reason', 'Manual force generation for first import',
    'property_external_id', p.external_id,
    'property_title', p.title,
    'city', p.city,
    'operation_type', p.operation_type,
    'property_type', p.property_type,
    'publish_on_portals', p.publish_on_portals
  ) as metadata_json,
  now() as created_at,
  now() as updated_at
FROM zp_sync.properties p
WHERE p.created_at >= '2025-08-28T05:25:00Z'  -- Properties from the recent import
  AND p.publish_on_portals = true  -- Only properties marked for portal publishing
  AND NOT EXISTS (
    SELECT 1 FROM zp_sync.tasks t 
    WHERE t.property_id = p.id AND t.type = 'PUBLISH'
  ); -- Avoid duplicates