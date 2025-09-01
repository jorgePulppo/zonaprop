-- Fix sync_logs API access for web interface
-- Create a public view or function to expose sync_logs from zp_sync schema

-- Option 1: Create public view (if zp_sync.sync_logs exists)
CREATE OR REPLACE VIEW public.sync_logs AS
SELECT 
  id,
  sync_timestamp,
  status,
  sync_duration_ms,
  total_properties_fetched,
  new_properties,
  updated_properties,
  properties_with_changes,
  error_message,
  created_at,
  notes
FROM zp_sync.sync_logs;

-- Grant permissions
GRANT SELECT ON public.sync_logs TO anon;
GRANT SELECT ON public.sync_logs TO authenticated;

-- Option 2: Create RPC function as alternative
CREATE OR REPLACE FUNCTION public.get_sync_logs_for_ui(p_limit integer DEFAULT 50)
RETURNS TABLE(
  id uuid,
  sync_timestamp timestamp with time zone,
  status text,
  sync_duration_ms integer,
  total_properties_fetched integer,
  new_properties integer,
  updated_properties integer,
  properties_with_changes integer,
  error_message text,
  created_at timestamp with time zone,
  notes text
) AS $$
BEGIN
  RETURN QUERY
  SELECT 
    sl.id,
    sl.sync_timestamp,
    sl.status,
    sl.sync_duration_ms,
    sl.total_properties_fetched,
    sl.new_properties,
    sl.updated_properties,
    sl.properties_with_changes,
    sl.error_message,
    sl.created_at,
    sl.notes
  FROM zp_sync.sync_logs sl
  ORDER BY sl.created_at DESC
  LIMIT p_limit;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant permissions to RPC function
GRANT EXECUTE ON FUNCTION public.get_sync_logs_for_ui TO anon;
GRANT EXECUTE ON FUNCTION public.get_sync_logs_for_ui TO authenticated;

-- Log the change
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes
) VALUES (
  'config_change',
  0,
  now(),
  'Created public sync_logs view and RPC function for web interface access'
);

COMMENT ON VIEW public.sync_logs IS 'Public view of sync_logs for web interface access';
COMMENT ON FUNCTION public.get_sync_logs_for_ui IS 'RPC function to get sync logs for web interface with proper permissions';