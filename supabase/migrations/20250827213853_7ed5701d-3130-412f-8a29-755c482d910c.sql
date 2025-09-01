-- Phase 3: Agency Credentials Backend
-- Create table for storing agency credentials

CREATE TABLE public.agency_credentials (
  id UUID NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  agency_name TEXT NOT NULL,
  credential_type TEXT NOT NULL, -- 'basic_auth', 'api_key', 'oauth', etc.
  username TEXT,
  password_encrypted TEXT,
  api_key_encrypted TEXT,
  oauth_token_encrypted TEXT,
  oauth_refresh_token_encrypted TEXT,
  additional_config JSONB DEFAULT '{}'::jsonb,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT now(),
  created_by UUID REFERENCES auth.users(id),
  
  -- Ensure unique agency credentials per type
  UNIQUE(agency_name, credential_type)
);

-- Enable RLS
ALTER TABLE public.agency_credentials ENABLE ROW LEVEL SECURITY;

-- Create policies for admin access only
CREATE POLICY "Admins can manage agency credentials" 
ON public.agency_credentials 
FOR ALL 
USING (is_admin());

-- Create trigger for updated_at
CREATE TRIGGER update_agency_credentials_updated_at
BEFORE UPDATE ON public.agency_credentials
FOR EACH ROW
EXECUTE FUNCTION public.update_updated_at_column();

-- Create function to get agency credentials (for edge functions)
CREATE OR REPLACE FUNCTION public.get_agency_credentials(p_agency_name text, p_credential_type text DEFAULT NULL)
RETURNS TABLE(
  id uuid,
  agency_name text,
  credential_type text,
  username text,
  password_encrypted text,
  api_key_encrypted text,
  oauth_token_encrypted text,
  oauth_refresh_token_encrypted text,
  additional_config jsonb,
  is_active boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  RETURN QUERY
  SELECT 
    ac.id,
    ac.agency_name,
    ac.credential_type,
    ac.username,
    ac.password_encrypted,
    ac.api_key_encrypted,
    ac.oauth_token_encrypted,
    ac.oauth_refresh_token_encrypted,
    ac.additional_config,
    ac.is_active
  FROM agency_credentials ac
  WHERE ac.agency_name = p_agency_name
    AND ac.is_active = true
    AND (p_credential_type IS NULL OR ac.credential_type = p_credential_type)
  ORDER BY ac.created_at DESC;
END;
$function$;

-- Create function to create/update agency credentials
CREATE OR REPLACE FUNCTION public.upsert_agency_credentials(
  p_agency_name text,
  p_credential_type text,
  p_username text DEFAULT NULL,
  p_password_encrypted text DEFAULT NULL,
  p_api_key_encrypted text DEFAULT NULL,
  p_oauth_token_encrypted text DEFAULT NULL,
  p_oauth_refresh_token_encrypted text DEFAULT NULL,
  p_additional_config jsonb DEFAULT '{}'::jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  result_id uuid;
BEGIN
  -- Only admins can manage credentials
  IF NOT is_admin() THEN
    RETURN jsonb_build_object('success', false, 'error', 'Unauthorized access');
  END IF;

  INSERT INTO agency_credentials (
    agency_name,
    credential_type,
    username,
    password_encrypted,
    api_key_encrypted,
    oauth_token_encrypted,
    oauth_refresh_token_encrypted,
    additional_config,
    created_by
  )
  VALUES (
    p_agency_name,
    p_credential_type,
    p_username,
    p_password_encrypted,
    p_api_key_encrypted,
    p_oauth_token_encrypted,
    p_oauth_refresh_token_encrypted,
    p_additional_config,
    auth.uid()
  )
  ON CONFLICT (agency_name, credential_type) 
  DO UPDATE SET
    username = EXCLUDED.username,
    password_encrypted = EXCLUDED.password_encrypted,
    api_key_encrypted = EXCLUDED.api_key_encrypted,
    oauth_token_encrypted = EXCLUDED.oauth_token_encrypted,
    oauth_refresh_token_encrypted = EXCLUDED.oauth_refresh_token_encrypted,
    additional_config = EXCLUDED.additional_config,
    updated_at = now()
  RETURNING id INTO result_id;

  RETURN jsonb_build_object(
    'success', true, 
    'id', result_id,
    'message', 'Agency credentials saved successfully'
  );
END;
$function$;

-- Create function to list agency credentials (without sensitive data)
CREATE OR REPLACE FUNCTION public.list_agency_credentials()
RETURNS TABLE(
  id uuid,
  agency_name text,
  credential_type text,
  username text,
  has_password boolean,
  has_api_key boolean,
  has_oauth_token boolean,
  additional_config jsonb,
  is_active boolean,
  created_at timestamp with time zone,
  updated_at timestamp with time zone
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
  -- Only admins can list credentials
  IF NOT is_admin() THEN
    RAISE EXCEPTION 'Unauthorized access';
  END IF;

  RETURN QUERY
  SELECT 
    ac.id,
    ac.agency_name,
    ac.credential_type,
    ac.username,
    (ac.password_encrypted IS NOT NULL) as has_password,
    (ac.api_key_encrypted IS NOT NULL) as has_api_key,
    (ac.oauth_token_encrypted IS NOT NULL) as has_oauth_token,
    ac.additional_config,
    ac.is_active,
    ac.created_at,
    ac.updated_at
  FROM agency_credentials ac
  ORDER BY ac.agency_name, ac.credential_type;
END;
$function$;