-- Actualizar funciones para usar el path correcto: 'Company: Name'

-- 1. Actualizar función de sync para usar path correcto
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
  SELECT DISTINCT TRIM(data_json->>'Company: Name') as company_name
  FROM properties 
  WHERE data_json->>'Company: Name' IS NOT NULL 
    AND data_json->>'Company: Name' != ''
    AND TRIM(data_json->>'Company: Name') != ''
    AND LENGTH(TRIM(data_json->>'Company: Name')) > 0
    AND NOT EXISTS (
      SELECT 1 FROM companies c 
      WHERE c.name = TRIM(data_json->>'Company: Name')
    )
  ON CONFLICT (name) DO NOTHING;
  
  GET DIAGNOSTICS inserted_count = ROW_COUNT;
  RETURN inserted_count;
END;
$function$;