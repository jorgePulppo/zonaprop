-- Fix companies function to extract from correct JSON field
CREATE OR REPLACE FUNCTION zp_get_companies_from_table()
RETURNS TABLE(company_name text)
LANGUAGE sql
SECURITY DEFINER
AS $$
  SELECT DISTINCT 
    data_json->>'Company: Name' as company_name
  FROM zp_sync.properties 
  WHERE data_json->>'Company: Name' IS NOT NULL
  AND data_json->>'Company: Name' != ''
  ORDER BY company_name;
$$;