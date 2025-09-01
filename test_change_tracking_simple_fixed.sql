-- Simple test to populate change tracking data manually (FIXED)
-- This will help us test the interface without waiting for complex fixes

-- Insert some sample change tracking data for testing
INSERT INTO zp_sync.property_changes (
  run_id, external_id, source, change_type,
  field_name, field_display_name, old_value, new_value,
  change_significance, requires_action
) VALUES 
  (
    '091f4139-2e16-406e-bab1-164f7c6f0e14',
    'test-property-1',
    'pulppo',
    'field_change',
    'listing.price.price',
    'Precio',
    '150000',
    '155000',
    'critical',
    true
  ),
  (
    '091f4139-2e16-406e-bab1-164f7c6f0e14',
    'test-property-1', 
    'pulppo',
    'field_change',
    'listing.title',
    'Título',
    'Casa antigua en venta',
    'Hermosa casa renovada en venta',
    'high',
    true
  ),
  (
    '091f4139-2e16-406e-bab1-164f7c6f0e14',
    'test-property-2',
    'pulppo', 
    'field_change',
    'attributes.bathrooms',
    'Baños',
    '2',
    '3',
    'medium',
    true
  ),
  (
    '091f4139-2e16-406e-bab1-164f7c6f0e14',
    'test-property-2',
    'pulppo',
    'field_change',
    'address.street',
    'Dirección',
    'Av. Corrientes 1234',
    'Av. Corrientes 1234 - Piso 5',
    'high',
    true
  ),
  (
    gen_random_uuid(),
    'test-property-3',
    'pulppo',
    'field_change', 
    'listing.description',
    'Descripción',
    'Descripción corta',
    'Descripción mucho más detallada con todas las características de la propiedad',
    'medium',
    false
  );

-- Insert some property update records  
INSERT INTO zp_sync.property_changes (
  run_id, external_id, source, change_type,
  old_hash, new_hash,
  change_significance, requires_action,
  new_data_json
) VALUES 
  (
    '091f4139-2e16-406e-bab1-164f7c6f0e14',
    'test-property-1',
    'pulppo',
    'property_update',
    'old-hash-123',
    'new-hash-456', 
    'medium',
    true,
    '{"company": {"name": "Inmobiliaria Central"}}'::jsonb
  ),
  (
    '091f4139-2e16-406e-bab1-164f7c6f0e14',
    'test-property-2',
    'pulppo',
    'property_update',
    'old-hash-789',
    'new-hash-abc',
    'high',
    true,
    '{"company": {"name": "Propiedades Premium"}}'::jsonb
  );

-- Log the test data creation using a valid status
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes,
  total_properties_fetched,
  new_properties,
  updated_properties,
  properties_with_changes
) VALUES (
  'config_change',  -- Using valid status instead of 'test_data'
  0,
  now(),
  'Inserted sample change tracking data for testing interface',
  0,
  0,
  0,
  0
);