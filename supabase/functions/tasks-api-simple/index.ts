import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  const supabaseClient = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
  );

  try {
    const url = new URL(req.url);
    const action = url.searchParams.get('action') || 'list';
    
    if (action === 'list') {
      const status = url.searchParams.get('status') === 'all' ? null : url.searchParams.get('status');
      const company = url.searchParams.get('company') === 'all' ? null : url.searchParams.get('company');
      const page = parseInt(url.searchParams.get('page') || '1');
      const limit = parseInt(url.searchParams.get('limit') || '50');

      console.log(`🔍 Simple Tasks query: status=${status}, company=${company}, page=${page}, limit=${limit}`);

      // Use our simple function
      const { data: tasks, error: tasksError } = await supabaseClient
        .rpc('zp_get_simple_tasks', {
          p_status: status
        });

      if (tasksError) {
        throw new Error(`Tasks query failed: ${tasksError.message}`);
      }

      let taskArray = tasks || [];
      
      // Apply company filter if specified
      if (company) {
        taskArray = taskArray.filter((task: any) => {
          const taskCompany = task.company_name || task.data_json?.['Company: Name'] || '';
          return taskCompany === company;
        });
      }
      
      const total = taskArray.length;
      const startIndex = (page - 1) * limit;
      const paginatedTasks = taskArray.slice(startIndex, startIndex + limit);

      console.log(`✅ Simple tasks query successful: ${paginatedTasks.length} tasks returned, total: ${total}`);

      return new Response(
        JSON.stringify({
          success: true,
          tasks: paginatedTasks,
          total: total,
          page: page,
          limit: limit,
          totalPages: Math.ceil(total / limit)
        }),
        {
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } else if (action === 'companies') {
      // Get companies
      const { data: companies, error: companiesError } = await supabaseClient
        .rpc('zp_get_companies_from_table');

      if (companiesError) {
        console.error('❌ Companies query failed:', companiesError.message);
        return new Response(
          JSON.stringify({ companies: [] }),
          {
            status: 200,
            headers: { 'Content-Type': 'application/json', ...corsHeaders }
          }
        );
      }

      // Transform from [{company_name: "..."}] to ["..."] 
      const companyNames = (companies || []).map((c: any) => c.company_name || c);

      return new Response(
        JSON.stringify({ companies: companyNames }),
        {
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } else if (action === 'stats') {
      // Get simple stats from tasks
      const { data: allTasks, error: statsError } = await supabaseClient
        .rpc('zp_get_simple_tasks', { p_status: null });

      if (statsError) {
        throw new Error(`Stats query failed: ${statsError.message}`);
      }

      const tasks = allTasks || [];
      const now = new Date();
      
      const stats = {
        total: tasks.length,
        pending: tasks.filter((t: any) => t.status === 'PENDING').length,
        in_progress: tasks.filter((t: any) => t.status === 'IN_PROGRESS').length,
        done: tasks.filter((t: any) => t.status === 'DONE').length,
        by_type: {
          publish: tasks.filter((t: any) => t.type === 'PUBLISH').length,
          unpublish: tasks.filter((t: any) => t.type === 'UNPUBLISH').length,
          update: tasks.filter((t: any) => t.type === 'UPDATE').length
        },
        sla_breakdown: {
          green: tasks.filter((t: any) => {
            if (!t.sla_deadline || t.status === 'DONE') return false;
            const deadline = new Date(t.sla_deadline);
            return deadline > new Date(now.getTime() + 2 * 60 * 60 * 1000); // more than 2 hours left
          }).length,
          yellow: tasks.filter((t: any) => {
            if (!t.sla_deadline || t.status === 'DONE') return false;
            const deadline = new Date(t.sla_deadline);
            return deadline <= new Date(now.getTime() + 2 * 60 * 60 * 1000) && deadline > now; // between 0-2 hours
          }).length,
          red: tasks.filter((t: any) => {
            if (!t.sla_deadline || t.status === 'DONE') return false;
            const deadline = new Date(t.sla_deadline);
            return deadline <= now; // overdue
          }).length
        }
      };

      return new Response(
        JSON.stringify(stats),
        {
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } else if (action === 'debug-companies') {
      // Debug companies - get all unique company names
      console.log('🔍 Debug: Getting all companies from properties...');
      
      const { data: allCompanies, error: debugError } = await supabaseClient
        .from('zp_sync.zp_properties')
        .select(`
          metadata_json,
          data_json
        `);

      if (debugError) {
        console.error('❌ Debug companies query failed:', debugError.message);
        return new Response(
          JSON.stringify({ companies: [], error: debugError.message }),
          {
            status: 200,
            headers: { 'Content-Type': 'application/json', ...corsHeaders }
          }
        );
      }

      // Extract company names manually
      const companySet = new Set();
      const companyDetails = [];
      
      (allCompanies || []).forEach((prop: any) => {
        const metadataJson = prop.metadata_json || {};
        const dataJson = prop.data_json || {};
        
        const companyName = metadataJson.company || 
                           dataJson.company?.name || 
                           dataJson['Company: Name'] || 
                           'Sin inmobiliaria';
        
        if (!companySet.has(companyName)) {
          companySet.add(companyName);
          companyDetails.push({
            name: companyName,
            from_metadata: !!metadataJson.company,
            from_data_company_name: !!(dataJson.company?.name),
            from_data_company_field: !!(dataJson['Company: Name']),
            sample_metadata: JSON.stringify(metadataJson).substring(0, 200),
            sample_data: JSON.stringify(dataJson).substring(0, 200)
          });
        }
      });

      console.log(`✅ Debug: Found ${companyDetails.length} unique companies`);
      
      return new Response(
        JSON.stringify({ 
          total_properties: allCompanies?.length || 0,
          unique_companies: companyDetails.length,
          companies: companyDetails.sort((a, b) => a.name.localeCompare(b.name))
        }),
        {
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } else if (action === 'update-status' && req.method === 'POST') {
      const body = await req.json();
      const { task_id, status } = body;

      if (!task_id || !status) {
        return new Response(
          JSON.stringify({ success: false, error: 'task_id and status are required' }),
          { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }

      const { data: updateResult, error: updateError } = await supabaseClient
        .rpc('zp_update_task_status', {
          p_task_id: task_id,
          p_status: status
        });

      if (updateError) {
        throw new Error(`Task status update failed: ${updateError.message}`);
      }

      return new Response(
        JSON.stringify({ success: true, data: updateResult }),
        {
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } else {
      return new Response(
        JSON.stringify({ success: false, error: 'Invalid action' }),
        { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );
    }

  } catch (error) {
    console.error('Simple Tasks API error:', error);
    return new Response(
      JSON.stringify({
        success: false,
        error: (error as Error).message
      }),
      {
        status: 500,
        headers: { 'Content-Type': 'application/json', ...corsHeaders }
      }
    );
  }
});