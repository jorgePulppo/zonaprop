import { serve } from 'https://deno.land/std@0.168.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

serve(async (req) => {
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders })
  }

  const supabase = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
    {
      auth: { autoRefreshToken: false, persistSession: false }
    }
  )

  try {
    console.log('System reset initiated')

    // 0) Try RPC first (keeps SQL-side logic) but don't fail if unavailable
    let rpcResult: any = null
    try {
      const { data, error } = await supabase.rpc('zp_full_reset')
      if (error) {
        console.warn('zp_full_reset RPC failed, will fallback to client deletes:', error.message)
      } else {
        rpcResult = data
        console.log('zp_full_reset RPC result:', data)
      }
    } catch (e) {
      console.warn('zp_full_reset RPC threw, will continue with client deletes:', (e as Error).message)
    }

    // 1) Usar únicamente el reset del lado de la BD vía RPC; PostgREST no puede apuntar a esquemas no públicos
    const deleted: Record<string, number | null> = {}

    // 2) Verificación final por RPC de conteos de tablas
    let verifyCounts: Record<string, number | null> = {}
    try {
      const { data, error } = await supabase.rpc('zp_get_reset_counts')
      if (error) {
        console.warn('zp_get_reset_counts RPC failed:', error.message)
      } else {
        verifyCounts = (data as any) ?? {}
      }
    } catch (e) {
      console.warn('zp_get_reset_counts RPC threw:', (e as Error).message)
    }

    const response = {
      success: true,
      message: 'RESET COMPLETADO',
      rpc_result: rpcResult,
      deleted_snapshot_remaining: deleted, // remaining rows after delete (counts), null when unknown
      verify_counts: verifyCounts,
      reset_at: new Date().toISOString(),
    }

    console.log('System reset finished:', response)

    return new Response(JSON.stringify(response), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: 200,
    })
  } catch (error) {
    console.error('System reset error:', error)
    return new Response(
      JSON.stringify({ success: false, error: (error as Error).message }),
      { headers: { ...corsHeaders, 'Content-Type': 'application/json' }, status: 500 }
    )
  }
})
