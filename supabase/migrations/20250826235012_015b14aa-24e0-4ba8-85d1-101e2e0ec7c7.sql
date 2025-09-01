-- Fix security issues from previous migration

-- Fix 1: Remove security definer from view (recreate as regular view)
DROP VIEW IF EXISTS public.public_properties;

-- Create regular view (not security definer) for public property listings
CREATE VIEW public.public_properties AS
SELECT 
  id,
  external_id,
  title,
  description,
  price,
  currency,
  operation_type,
  property_type,
  address,
  neighborhood,
  city,
  province,
  country,
  postal_code,
  total_surface,
  covered_surface,
  rooms,
  bedrooms,
  bathrooms,
  suites,
  garage,
  features,
  amenities,
  images,
  listing_url,
  created_at,
  updated_at
FROM public.properties;

-- Grant access to the public view
GRANT SELECT ON public.public_properties TO anon, authenticated;

-- Fix 2: Add search_path to functions for security
CREATE OR REPLACE FUNCTION public.is_admin(check_user_id UUID DEFAULT auth.uid())
RETURNS BOOLEAN AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1 FROM public.profiles 
    WHERE user_id = check_user_id AND role = 'admin'
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public;

CREATE OR REPLACE FUNCTION public.owns_application(app_id UUID, user_ip TEXT DEFAULT NULL)
RETURNS BOOLEAN AS $$
BEGIN
  -- If authenticated, check by user_id in future
  -- For now, allow access by IP for anonymous submissions
  IF user_ip IS NOT NULL THEN
    RETURN EXISTS (
      SELECT 1 FROM public.applications 
      WHERE id = app_id AND ip = user_ip
    );
  END IF;
  RETURN FALSE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path = public;

-- Update existing function to have search_path
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SET search_path = public;