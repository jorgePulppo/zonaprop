import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL')!
  const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  const supabase = createClient(supabaseUrl, supabaseServiceKey)

  try {
    console.log('🚨 EMERGENCY CLEANUP: Starting disk space recovery...')
    
    const results = []
    
    // 1. Clean stage_media (4.8 GB) - Keep only last 6 hours
    console.log('1️⃣ Cleaning stage_media table (4.8 GB)...')
    
    const { data: mediaDeleteResult, error: mediaError } = await supabase
      .from('stage_media')
      .delete()
      .lt('created_at', new Date(Date.now() - 6 * 60 * 60 * 1000).toISOString())
    
    if (mediaError) {
      console.error('❌ stage_media cleanup failed:', mediaError)
      results.push({ table: 'stage_media', status: 'error', error: mediaError.message })
    } else {
      console.log('✅ stage_media cleanup completed')
      results.push({ table: 'stage_media', status: 'success', message: 'Old records deleted' })
    }
    
    // 2. Clean stage_properties (1.8 GB) - Keep only last 6 hours  
    console.log('2️⃣ Cleaning stage_properties table (1.8 GB)...')
    
    const { data: propertiesDeleteResult, error: propertiesError } = await supabase
      .from('stage_properties')
      .delete()
      .lt('created_at', new Date(Date.now() - 6 * 60 * 60 * 1000).toISOString())
    
    if (propertiesError) {
      console.error('❌ stage_properties cleanup failed:', propertiesError)
      results.push({ table: 'stage_properties', status: 'error', error: propertiesError.message })
    } else {
      console.log('✅ stage_properties cleanup completed')
      results.push({ table: 'stage_properties', status: 'success', message: 'Old records deleted' })
    }
    
    // 3. Try to get final sizes (this might work even in read-only mode for SELECT)
    console.log('3️⃣ Checking remaining sizes...')
    
    try {
      const { data: sizeCheck, error: sizeError } = await supabase.rpc('get_table_sizes')
      
      if (!sizeError && sizeCheck) {
        results.push({ table: 'size_check', status: 'success', data: sizeCheck })
      }
    } catch (sizeCheckError) {
      console.log('Size check not available:', sizeCheckError)
    }
    
    console.log('🎉 Emergency cleanup completed!')
    
    return new Response(
      JSON.stringify({
        success: true,
        message: 'Emergency cleanup completed',
        space_recovered_estimate: '~6.6 GB',
        results,
        timestamp: new Date().toISOString()
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 200,
      }
    )

  } catch (error) {
    console.error('❌ Emergency cleanup failed:', error)
    
    return new Response(
      JSON.stringify({
        success: false,
        error: error.message,
        message: 'Emergency cleanup failed - database may still be in read-only mode',
        timestamp: new Date().toISOString()
      }),
      {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 500,
      }
    )
  }
})