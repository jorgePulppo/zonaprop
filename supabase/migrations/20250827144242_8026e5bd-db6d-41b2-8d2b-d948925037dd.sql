-- Add missing is_active column to portal_links table
ALTER TABLE zp_sync.portal_links 
ADD COLUMN is_active boolean NOT NULL DEFAULT true;

-- Now generate tasks for the existing properties
-- We'll create tasks for properties that don't have active portal links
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
  p.id,
  'PUBLISH' as type,
  'PENDING' as status,
  100 as priority_score,
  now() + interval '2 hours' as sla_deadline,
  jsonb_build_object(
    'reason', 'Property needs to be published',
    'city', p.city,
    'price', p.price
  ) as metadata_json,
  now() as created_at,
  now() as updated_at
FROM zp_sync.properties p
WHERE NOT EXISTS (
  SELECT 1 FROM zp_sync.portal_links pl 
  WHERE pl.property_id = p.id 
    AND pl.portal_name = 'zonaprop' 
    AND pl.is_active = true
);