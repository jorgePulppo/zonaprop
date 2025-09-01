-- Sistema de hash para detectar cambios en campos relevantes

-- Función para calcular hash de campos críticos de una propiedad
CREATE OR REPLACE FUNCTION zp_sync.calculate_property_hash(property_data JSONB)
RETURNS TEXT AS $$
DECLARE
  relevant_fields JSONB;
BEGIN
  -- Extraer solo los campos relevantes para generar hash estable
  relevant_fields := jsonb_build_object(
    'publish_on_portals', property_data->'listing'->'publishOnPortals',
    'status_last', property_data->'status'->'last',
    'finished_at', property_data->'finishedAt',
    'title', property_data->'listing'->'title',
    'description', property_data->'listing'->'description',
    'price', property_data->'listing'->'price'->'price',
    'currency', property_data->'listing'->'price'->'currency',
    'operation', property_data->'listing'->'operation',
    'type', property_data->'type',
    'address', jsonb_build_object(
      'street', property_data->'address'->'street',
      'apartment', property_data->'address'->'apartment',
      'floor', property_data->'address'->'floor',
      'public_street', property_data->'address'->'publicStreet',
      'is_rounded', property_data->'listing'->'addressIsRounded',
      'city', property_data->'address'->'city'->'name',
      'neighborhood', property_data->'address'->'neighborhood'->'name',
      'province', property_data->'address'->'state'->'name',
      'zip', property_data->'address'->'zip'
    ),
    'attributes', jsonb_build_object(
      'suites', property_data->'attributes'->'suites',
      'bathrooms', property_data->'attributes'->'bathrooms',
      'toilettes', property_data->'attributes'->'toilettes',
      'spaces', property_data->'attributes'->'spaces',
      'parkings', property_data->'attributes'->'parkings',
      'roofed_surface', property_data->'attributes'->'roofedSurface',
      'semiroofed_surface', property_data->'attributes'->'semiroofedSurface',
      'unroofed_surface', property_data->'attributes'->'unroofedSurface',
      'total_surface', property_data->'attributes'->'totalSurface',
      'year_build', property_data->'attributes'->'yearBuild',
      'condition', property_data->'attributes'->'condition',
      'orientation', property_data->'attributes'->'orientation'
    ),
    'watermark_images', property_data->'watermarkImages',
    'videos', property_data->'videos',
    'virtual_tour', property_data->'virtualTour'
  );
  
  -- Generar hash SHA256 de los campos relevantes
  RETURN encode(digest(relevant_fields::text, 'sha256'), 'hex');
END;
$$ LANGUAGE plpgsql STABLE SET search_path = zp_sync;

-- Función para hacer merge de staging a tablas finales
CREATE OR REPLACE FUNCTION zp_sync.merge_staging_to_final(p_run_id UUID)
RETURNS TABLE(
  new_properties INTEGER,
  updated_properties INTEGER,
  unchanged_properties INTEGER,
  total_processed INTEGER
) AS $$
DECLARE
  v_new_count INTEGER := 0;
  v_updated_count INTEGER := 0;
  v_unchanged_count INTEGER := 0;
  v_total_count INTEGER := 0;
BEGIN
  -- Contar total de propiedades en staging
  SELECT COUNT(*) INTO v_total_count 
  FROM zp_sync.stage_properties 
  WHERE run_id = p_run_id;

  -- Merge propiedades desde staging a tabla final
  WITH upsert_result AS (
    INSERT INTO zp_sync.properties (
      external_id, source, agency_id, data_json, hash_relevante,
      title, description, price, currency, operation_type, property_type,
      publish_on_portals, status_last, finished_at,
      address_street, address_apartment, address_floor, address_public_street, 
      address_is_rounded, city, neighborhood, province, country, postal_code,
      suites, bathrooms, toilettes, spaces, parkings,
      roofed_surface, semiroofed_surface, unroofed_surface, total_surface,
      year_build, condition, orientation, agent_email, internal_id,
      pulppo_created_at, pulppo_updated_at
    )
    SELECT 
      s.external_id, s.source, NULL, s.data_json, s.hash_relevante,
      s.title, s.description, s.price, s.currency, s.operation_type, s.property_type,
      s.publish_on_portals, s.status_last, s.finished_at,
      s.address_street, s.address_apartment, s.address_floor, s.address_public_street,
      s.address_is_rounded, s.city, s.neighborhood, s.province, s.country, s.postal_code,
      s.suites, s.bathrooms, s.toilettes, s.spaces, s.parkings,
      s.roofed_surface, s.semiroofed_surface, s.unroofed_surface, s.total_surface,
      s.year_build, s.condition, s.orientation, s.agent_email, s.internal_id,
      s.pulppo_created_at, s.pulppo_updated_at
    FROM zp_sync.stage_properties s
    WHERE s.run_id = p_run_id
    ON CONFLICT (source, external_id) DO UPDATE SET
      hash_relevante = EXCLUDED.hash_relevante,
      title = EXCLUDED.title,
      description = EXCLUDED.description,
      price = EXCLUDED.price,
      currency = EXCLUDED.currency,
      operation_type = EXCLUDED.operation_type,
      property_type = EXCLUDED.property_type,
      publish_on_portals = EXCLUDED.publish_on_portals,
      status_last = EXCLUDED.status_last,
      finished_at = EXCLUDED.finished_at,
      address_street = EXCLUDED.address_street,
      address_apartment = EXCLUDED.address_apartment,
      address_floor = EXCLUDED.address_floor,
      address_public_street = EXCLUDED.address_public_street,
      address_is_rounded = EXCLUDED.address_is_rounded,
      city = EXCLUDED.city,
      neighborhood = EXCLUDED.neighborhood,
      province = EXCLUDED.province,
      country = EXCLUDED.country,
      postal_code = EXCLUDED.postal_code,
      suites = EXCLUDED.suites,
      bathrooms = EXCLUDED.bathrooms,
      toilettes = EXCLUDED.toilettes,
      spaces = EXCLUDED.spaces,
      parkings = EXCLUDED.parkings,
      roofed_surface = EXCLUDED.roofed_surface,
      semiroofed_surface = EXCLUDED.semiroofed_surface,
      unroofed_surface = EXCLUDED.unroofed_surface,
      total_surface = EXCLUDED.total_surface,
      year_build = EXCLUDED.year_build,
      condition = EXCLUDED.condition,
      orientation = EXCLUDED.orientation,
      agent_email = EXCLUDED.agent_email,
      internal_id = EXCLUDED.internal_id,
      pulppo_created_at = EXCLUDED.pulppo_created_at,
      pulppo_updated_at = EXCLUDED.pulppo_updated_at,
      data_json = EXCLUDED.data_json,
      updated_at = now()
    WHERE zp_sync.properties.hash_relevante IS DISTINCT FROM EXCLUDED.hash_relevante
    RETURNING 
      CASE WHEN zp_sync.properties.created_at = zp_sync.properties.updated_at 
           THEN 'new' 
           ELSE 'updated' 
      END as change_type
  )
  SELECT 
    COUNT(*) FILTER (WHERE change_type = 'new') as new_props,
    COUNT(*) FILTER (WHERE change_type = 'updated') as upd_props
  INTO v_new_count, v_updated_count
  FROM upsert_result;

  v_unchanged_count := v_total_count - v_new_count - v_updated_count;

  -- Limpiar staging tables de esta corrida
  DELETE FROM zp_sync.stage_properties WHERE run_id = p_run_id;
  DELETE FROM zp_sync.stage_media WHERE run_id = p_run_id;

  RETURN QUERY SELECT v_new_count, v_updated_count, v_unchanged_count, v_total_count;
END;
$$ LANGUAGE plpgsql SET search_path = zp_sync;