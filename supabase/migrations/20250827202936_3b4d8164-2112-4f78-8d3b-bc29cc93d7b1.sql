-- Actualizar función zp_stage_properties_insert para incluir expenses y expenses_included
CREATE OR REPLACE FUNCTION public.zp_stage_properties_insert(p_rows jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'zp_sync'
AS $function$
DECLARE
  inserted integer := 0;
BEGIN
  IF p_rows IS NULL OR jsonb_array_length(p_rows) = 0 THEN
    RETURN 0;
  END IF;

  INSERT INTO stage_properties (
    run_id, external_id, source, data_json, hash_relevante,
    title, description, price, currency, operation_type, property_type,
    publish_on_portals, status_last, finished_at,
    address_street, address_apartment, address_floor, address_public_street, address_is_rounded,
    city, neighborhood, province, country, postal_code,
    suites, bathrooms, toilettes, spaces, parkings,
    roofed_surface, semiroofed_surface, unroofed_surface, total_surface,
    year_build, condition, orientation,
    expenses, expenses_included,
    agent_email, internal_id, pulppo_created_at, pulppo_updated_at
  )
  SELECT
    (r->>'run_id')::uuid,
    r->>'external_id',
    r->>'source',
    (r->'data_json')::jsonb,
    r->>'hash_relevante',
    r->>'title',
    r->>'description',
    NULLIF(r->>'price','')::numeric,
    COALESCE(r->>'currency','ARS'),
    r->>'operation_type',
    r->>'property_type',
    COALESCE((r->>'publish_on_portals')::boolean, false),
    r->>'status_last',
    (r->>'finished_at')::timestamptz,
    r->>'address_street',
    r->>'address_apartment',
    r->>'address_floor',
    r->>'address_public_street',
    COALESCE((r->>'address_is_rounded')::boolean, false),
    r->>'city',
    r->>'neighborhood',
    r->>'province',
    COALESCE(r->>'country','Argentina'),
    r->>'postal_code',
    NULLIF(r->>'suites','')::int,
    NULLIF(r->>'bathrooms','')::int,
    NULLIF(r->>'toilettes','')::int,
    NULLIF(r->>'spaces','')::int,
    NULLIF(r->>'parkings','')::int,
    NULLIF(r->>'roofed_surface','')::numeric,
    NULLIF(r->>'semiroofed_surface','')::numeric,
    NULLIF(r->>'unroofed_surface','')::numeric,
    NULLIF(r->>'total_surface','')::numeric,
    NULLIF(r->>'year_build','')::int,
    r->>'condition',
    r->>'orientation',
    NULLIF(r->>'expenses','')::numeric,
    COALESCE((r->>'expenses_included')::boolean, false),
    r->>'agent_email',
    r->>'internal_id',
    (r->>'pulppo_created_at')::timestamptz,
    (r->>'pulppo_updated_at')::timestamptz
  FROM jsonb_array_elements(p_rows) AS r;

  GET DIAGNOSTICS inserted = ROW_COUNT;
  RETURN inserted;
END; $function$;