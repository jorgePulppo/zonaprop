-- Create companies table for efficient filtering
CREATE TABLE IF NOT EXISTS zp_sync.companies (
  id SERIAL PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Create index for fast lookups
CREATE INDEX IF NOT EXISTS idx_companies_name ON zp_sync.companies(name);

-- Insert unique company names from existing properties
INSERT INTO zp_sync.companies (name)
SELECT DISTINCT (data_json->'company'->>'name') as company_name
FROM zp_sync.properties 
WHERE data_json->'company'->>'name' IS NOT NULL 
  AND data_json->'company'->>'name' != ''
  AND TRIM(data_json->'company'->>'name') != ''
ON CONFLICT (name) DO NOTHING;

-- Create optimized function to get companies from the new table
CREATE OR REPLACE FUNCTION public.zp_get_companies_from_table()
RETURNS text[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  companies_array text[];
BEGIN
  SELECT ARRAY(
    SELECT name
    FROM companies 
    ORDER BY name
  ) INTO companies_array;
  
  RETURN companies_array;
END;
$function$;

-- Create function to sync new companies (for future use)
CREATE OR REPLACE FUNCTION public.zp_sync_companies()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  inserted_count INTEGER;
BEGIN
  INSERT INTO companies (name)
  SELECT DISTINCT (data_json->'company'->>'name') as company_name
  FROM properties 
  WHERE data_json->'company'->>'name' IS NOT NULL 
    AND data_json->'company'->>'name' != ''
    AND TRIM(data_json->'company'->>'name') != ''
    AND NOT EXISTS (
      SELECT 1 FROM companies c 
      WHERE c.name = (data_json->'company'->>'name')
    )
  ON CONFLICT (name) DO NOTHING;
  
  GET DIAGNOSTICS inserted_count = ROW_COUNT;
  RETURN inserted_count;
END;
$function$;