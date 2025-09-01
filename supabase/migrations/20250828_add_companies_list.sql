-- Create optimized function to get unique companies list
CREATE OR REPLACE FUNCTION public.zp_get_companies_list()
RETURNS text[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $function$
DECLARE
  companies_array text[];
BEGIN
  SELECT ARRAY(
    SELECT DISTINCT (data_json->'company'->>'name')
    FROM properties 
    WHERE data_json->'company'->>'name' IS NOT NULL 
      AND data_json->'company'->>'name' != ''
    ORDER BY (data_json->'company'->>'name')
  ) INTO companies_array;
  
  RETURN companies_array;
END;
$function$;