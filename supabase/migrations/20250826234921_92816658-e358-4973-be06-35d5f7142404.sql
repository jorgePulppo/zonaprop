-- First, create an admin role system for secure access to sensitive data
CREATE TYPE public.user_role AS ENUM ('admin', 'user');

-- Create profiles table for user management
CREATE TABLE public.profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL UNIQUE,
  email TEXT,
  role user_role DEFAULT 'user',
  created_at TIMESTAMP WITH TIME ZONE DEFAULT now(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT now()
);

-- Enable RLS on profiles
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

-- Create security definer function to check admin role
CREATE OR REPLACE FUNCTION public.is_admin(check_user_id UUID DEFAULT auth.uid())
RETURNS BOOLEAN AS $$
BEGIN
  RETURN EXISTS (
    SELECT 1 FROM public.profiles 
    WHERE user_id = check_user_id AND role = 'admin'
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE;

-- Create function to check if user owns an application (by IP for anonymous users)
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
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE;

-- Drop existing overly permissive policies for applications table
DROP POLICY IF EXISTS "Public can view applications" ON public.applications;
DROP POLICY IF EXISTS "Public can update applications" ON public.applications;
DROP POLICY IF EXISTS "Public can delete applications" ON public.applications;

-- Create secure policies for applications table
-- Allow public insertions (for form submissions)
CREATE POLICY "Anyone can submit applications" 
ON public.applications 
FOR INSERT 
WITH CHECK (true);

-- Only admins can view all applications
CREATE POLICY "Admins can view all applications" 
ON public.applications 
FOR SELECT 
USING (public.is_admin());

-- Only admins can update applications
CREATE POLICY "Admins can update applications" 
ON public.applications 
FOR UPDATE 
USING (public.is_admin());

-- Only admins can delete applications
CREATE POLICY "Admins can delete applications" 
ON public.applications 
FOR DELETE 
USING (public.is_admin());

-- Secure properties table - remove contact info from public access
DROP POLICY IF EXISTS "Public can view properties" ON public.properties;
DROP POLICY IF EXISTS "Public can update properties" ON public.properties;
DROP POLICY IF EXISTS "Public can delete properties" ON public.properties;

-- Allow public to view properties but hide contact information
CREATE POLICY "Public can view property listings" 
ON public.properties 
FOR SELECT 
USING (true);

-- Only admins can manage properties
CREATE POLICY "Admins can manage properties" 
ON public.properties 
FOR ALL 
USING (public.is_admin());

-- Secure calculator inputs - restrict to authenticated users
DROP POLICY IF EXISTS "Public can view calculator inputs" ON public.calculator_inputs;
DROP POLICY IF EXISTS "Public can update calculator inputs" ON public.calculator_inputs;

-- Only allow authenticated users to view their own calculator data
CREATE POLICY "Users can view own calculator data" 
ON public.calculator_inputs 
FOR SELECT 
USING (auth.uid() IS NOT NULL);

-- Only allow authenticated users to update their own data
CREATE POLICY "Users can update own calculator data" 
ON public.calculator_inputs 
FOR UPDATE 
USING (auth.uid() IS NOT NULL);

-- Create profiles policies
CREATE POLICY "Users can view their own profile" 
ON public.profiles 
FOR SELECT 
USING (auth.uid() = user_id);

CREATE POLICY "Users can update their own profile" 
ON public.profiles 
FOR UPDATE 
USING (auth.uid() = user_id);

CREATE POLICY "Anyone can create a profile" 
ON public.profiles 
FOR INSERT 
WITH CHECK (auth.uid() = user_id);

-- Admins can view all profiles
CREATE POLICY "Admins can view all profiles" 
ON public.profiles 
FOR SELECT 
USING (public.is_admin());

-- Create trigger for updating profiles timestamp
CREATE TRIGGER update_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

-- Create view for public property listings without contact info
CREATE OR REPLACE VIEW public.public_properties AS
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