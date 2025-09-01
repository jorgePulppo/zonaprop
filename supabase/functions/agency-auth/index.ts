import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface AgencyAuthRequest {
  action: 'login' | 'test_credentials' | 'get_credentials';
  agency_name: string;
  credential_type?: string;
  username?: string;
  password?: string;
  api_key?: string;
}

interface AgencyCredentials {
  id: string;
  agency_name: string;
  credential_type: string;
  username?: string;
  password_encrypted?: string;
  api_key_encrypted?: string;
  oauth_token_encrypted?: string;
  oauth_refresh_token_encrypted?: string;
  additional_config: any;
  is_active: boolean;
}

// Simple encryption/decryption for demo purposes
// In production, use proper encryption like AES with a secure key
function simpleEncrypt(text: string): string {
  return btoa(text); // Base64 encoding - NOT secure for production
}

function simpleDecrypt(encrypted: string): string {
  return atob(encrypted); // Base64 decoding - NOT secure for production
}

async function authenticateWithAgency(
  agencyName: string, 
  credentials: AgencyCredentials
): Promise<{ success: boolean; message: string; session_token?: string }> {
  
  console.log(`🔑 Authenticating with ${agencyName} using ${credentials.credential_type}`);
  
  try {
    switch (agencyName.toLowerCase()) {
      case 'zonaprop':
        return await authenticateZonaprop(credentials);
      case 'mercadolibre':
        return await authenticateMercadoLibre(credentials);
      case 'properati':
        return await authenticateProperati(credentials);
      default:
        return { success: false, message: `Authentication not implemented for ${agencyName}` };
    }
  } catch (error) {
    console.error(`❌ Agency auth error for ${agencyName}:`, error);
    return { success: false, message: `Authentication failed: ${(error as Error).message}` };
  }
}

async function authenticateZonaprop(credentials: AgencyCredentials) {
  if (credentials.credential_type === 'basic_auth') {
    const username = credentials.username;
    const password = credentials.password_encrypted ? simpleDecrypt(credentials.password_encrypted) : null;
    
    if (!username || !password) {
      return { success: false, message: 'Missing username or password for Zonaprop' };
    }
    
    // Simulate Zonaprop API call
    // In real implementation, make actual HTTP request to Zonaprop's API
    console.log(`🏠 Attempting Zonaprop login for user: ${username}`);
    
    // Mock successful authentication
    const sessionToken = `zp_session_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
    
    return {
      success: true,
      message: 'Successfully authenticated with Zonaprop',
      session_token: sessionToken
    };
  }
  
  return { success: false, message: 'Unsupported credential type for Zonaprop' };
}

async function authenticateMercadoLibre(credentials: AgencyCredentials) {
  if (credentials.credential_type === 'api_key') {
    const apiKey = credentials.api_key_encrypted ? simpleDecrypt(credentials.api_key_encrypted) : null;
    
    if (!apiKey) {
      return { success: false, message: 'Missing API key for MercadoLibre' };
    }
    
    console.log(`🛒 Attempting MercadoLibre authentication with API key`);
    
    // Mock successful authentication
    const sessionToken = `ml_session_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
    
    return {
      success: true,
      message: 'Successfully authenticated with MercadoLibre',
      session_token: sessionToken
    };
  }
  
  return { success: false, message: 'Unsupported credential type for MercadoLibre' };
}

async function authenticateProperati(credentials: AgencyCredentials) {
  if (credentials.credential_type === 'oauth') {
    const oauthToken = credentials.oauth_token_encrypted ? simpleDecrypt(credentials.oauth_token_encrypted) : null;
    
    if (!oauthToken) {
      return { success: false, message: 'Missing OAuth token for Properati' };
    }
    
    console.log(`🏢 Attempting Properati OAuth authentication`);
    
    // Mock successful authentication
    const sessionToken = `prop_session_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
    
    return {
      success: true,
      message: 'Successfully authenticated with Properati',
      session_token: sessionToken
    };
  }
  
  return { success: false, message: 'Unsupported credential type for Properati' };
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );

    const { action, agency_name, credential_type, username, password, api_key }: AgencyAuthRequest = await req.json();
    console.log(`🔐 Agency auth ${action} for ${agency_name}`);

    if (action === 'get_credentials') {
      // Get credentials from database
      const { data: credentials, error } = await supabaseClient
        .rpc('get_agency_credentials', { 
          p_agency_name: agency_name,
          p_credential_type: credential_type || null
        });

      if (error) {
        console.error('❌ Error fetching credentials:', error);
        return new Response(
          JSON.stringify({ success: false, error: error.message }), 
          { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }

      // Return credentials without sensitive data for client-side use
      const safeCredentials = credentials?.map((cred: any) => ({
        id: cred.id,
        agency_name: cred.agency_name,
        credential_type: cred.credential_type,
        username: cred.username,
        has_password: !!cred.password_encrypted,
        has_api_key: !!cred.api_key_encrypted,
        has_oauth_token: !!cred.oauth_token_encrypted,
        additional_config: cred.additional_config,
        is_active: cred.is_active
      })) || [];

      return new Response(
        JSON.stringify({ 
          success: true, 
          credentials: safeCredentials 
        }), 
        { status: 200, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );
    }

    if (action === 'login' || action === 'test_credentials') {
      // Get stored credentials
      const { data: credentials, error } = await supabaseClient
        .rpc('get_agency_credentials', { 
          p_agency_name: agency_name,
          p_credential_type: credential_type || null
        });

      if (error || !credentials || credentials.length === 0) {
        return new Response(
          JSON.stringify({ 
            success: false, 
            error: `No credentials found for ${agency_name}` 
          }), 
          { status: 404, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }

      // Use the first matching credential
      const credential = credentials[0];
      
      // Attempt authentication
      const authResult = await authenticateWithAgency(agency_name, credential);

      if (action === 'test_credentials') {
        return new Response(
          JSON.stringify({
            success: authResult.success,
            message: authResult.message,
            tested_credential_type: credential.credential_type
          }), 
          { 
            status: authResult.success ? 200 : 401, 
            headers: { 'Content-Type': 'application/json', ...corsHeaders } 
          }
        );
      }

      // For login action, return session token if successful
      return new Response(
        JSON.stringify({
          success: authResult.success,
          message: authResult.message,
          session_token: authResult.session_token,
          agency_name: agency_name,
          credential_type: credential.credential_type
        }), 
        { 
          status: authResult.success ? 200 : 401, 
          headers: { 'Content-Type': 'application/json', ...corsHeaders } 
        }
      );
    }

    return new Response(
      JSON.stringify({ success: false, error: 'Invalid action' }), 
      { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );
      
  } catch (error) {
    console.error('❌ Agency auth error:', error);
    return new Response(
      JSON.stringify({ success: false, error: (error as Error).message }), 
      { status: 500, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );
  }
});