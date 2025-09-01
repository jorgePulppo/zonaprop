import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface PulppoProperty {
  _id: string;
  company?: { name: string };
  internalId?: string;
  status?: { last: string };
  listing?: {
    publishOnPortals: boolean;
    price?: { currency: string; price: number };
  };
}

Deno.serve(async (req) => {
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    const supabaseClient = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    );

    console.log('Starting Pulppo health check...');

    const pulppoUrl = 'https://metabase.pulppo.ar/public/question/a22d513f-4483-4732-b076-7fe2aaf85f4a.json';

    // Use a short timeout and avoid downloading the full JSON to prevent worker limit
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort('timeout'), 8000);

    let headStatus: number | null = null;
    let headOk = false;
    let headContentType: string | null = null;
    let headContentLength: string | null = null;

    try {
      const headResp = await fetch(pulppoUrl, { method: 'HEAD', signal: controller.signal });
      headStatus = headResp.status;
      headOk = headResp.ok;
      headContentType = headResp.headers.get('content-type');
      headContentLength = headResp.headers.get('content-length');
      console.log('HEAD status:', headStatus, 'CT:', headContentType, 'CL:', headContentLength);
    } catch (e) {
      console.log('HEAD request failed:', (e as any)?.message || e);
    }

    // Fallback: GET but only read a very small sample to validate reachability
    let getStatus: number | null = null;
    let getOk = false;
    let bytesRead = 0;
    let looksLikeJSON = false;
    let sampleText = '';
    let fetchDuration = 0;

    try {
      const start = Date.now();
      const resp = await fetch(pulppoUrl, {
        method: 'GET',
        headers: {
          'Accept': 'application/json'
        },
        signal: controller.signal,
      });
      fetchDuration = Date.now() - start;
      getStatus = resp.status;
      getOk = resp.ok;
      const reader = resp.body?.getReader();
      if (reader) {
        const maxBytes = 8192; // read up to 8KB only
        let done = false;
        while (!done && bytesRead < maxBytes) {
          const { value, done: d } = await reader.read();
          done = d || false;
          if (value) {
            bytesRead += value.byteLength;
            sampleText += new TextDecoder().decode(value);
          }
        }
        try { await reader.cancel(); } catch (_) { /* noop */ }
      }
      const trimmed = sampleText.trim().slice(0, 256);
      looksLikeJSON = trimmed.startsWith('{') || trimmed.startsWith('[');
    } catch (e) {
      console.log('GET sample failed:', (e as any)?.message || e);
    } finally {
      clearTimeout(timeoutId);
    }

    const analysis = {
      head: { ok: headOk, status: headStatus, content_type: headContentType, content_length: headContentLength },
      get_sample: { ok: getOk, status: getStatus, bytes_read: bytesRead, looks_like_json: looksLikeJSON, fetch_duration_ms: fetchDuration },
    };

    console.log('Health analysis:', analysis);

    // Log health check in sync_runs (dry run)
    const { error: logError } = await supabaseClient
      .from('zp_sync.sync_runs')
      .insert({
        status: (headOk || getOk) ? 'COMPLETED' : 'FAILED',
        ended_at: new Date().toISOString(),
        dry_run: true,
        total_processed: 0,
        metrics_json: { type: 'health_check', ...analysis }
      });
    if (logError) console.error('Error logging health check:', logError);

    return new Response(
      JSON.stringify({ success: (headOk || getOk), ...analysis, timestamp: new Date().toISOString() }),
      { status: (headOk || getOk) ? 200 : 502, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
    );

  } catch (error) {
    console.error('❌ Health check failed:', error);

    return new Response(
      JSON.stringify({
        success: false,
        error: error.message,
        timestamp: new Date().toISOString()
      }),
      {
        status: 500,
        headers: {
          'Content-Type': 'application/json',
          ...corsHeaders,
        },
      }
    );
  }
});