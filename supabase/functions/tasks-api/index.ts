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
    let action = url.searchParams.get('action') || 'list';
    
    // For POST requests, also check the body for action
    if (req.method === 'POST') {
      try {
        const body = await req.json();
        if (body.action) {
          action = body.action;
        }
        // Reset the request body for later use
        req = new Request(req.url, {
          method: req.method,
          headers: req.headers,
          body: JSON.stringify(body)
        });
      } catch (e) {
        // If body parsing fails, continue with URL action
      }
    }

    if (action === 'list') {
      // Get tasks with filters
      const type = url.searchParams.get('type') === 'all' ? null : url.searchParams.get('type');
      const status = url.searchParams.get('status') === 'all' ? null : url.searchParams.get('status');  
      const city = url.searchParams.get('city') === 'all' ? null : url.searchParams.get('city');
      const search = url.searchParams.get('search') || null;
      const company = url.searchParams.get('company') === 'all' ? null : url.searchParams.get('company');
      
      // Pagination parameters
      const page = parseInt(url.searchParams.get('page') || '1');
      const limit = parseInt(url.searchParams.get('limit') || '50');
      const offset = (page - 1) * limit;

      console.log(`🔍 Tasks query: type=${type}, status=${status}, company=${company}, search=${search}, page=${page}, limit=${limit}`);
      const startTime = Date.now();

      // Use the new paginated function
      const { data: result, error: tasksError } = await supabaseClient
        .rpc('zp_get_tasks_with_details_paginated', {
          p_type: type,
          p_status: status,
          p_city: city,
          p_search: search,
          p_company: company,
          p_limit: limit,
          p_offset: offset
        });

      console.log(`⏱️  Query took ${Date.now() - startTime}ms, error:`, tasksError?.message || 'none');
      console.log('Raw result structure:', JSON.stringify(result, null, 2).substring(0, 500) + '...');

      if (tasksError) {
        console.error('❌ Paginated function failed, using limited fallback:', tasksError.message);
        
        // Fallback with limited results - better than nothing
        const { data: tasks, error: fallbackError } = await supabaseClient
          .rpc('zp_get_tasks_with_details', {
            p_type: type,
            p_status: status,
            p_city: city,
            p_search: search
          });

        if (fallbackError) {
          throw new Error(`Fallback tasks query failed: ${fallbackError.message}`);
        }

        // Transform and limit results manually
        let transformedTasks = (tasks || []).map((task: any) => {
          const dataJson = task.data_json || {};
          return {
            ...task,
            company_name: dataJson.company?.name || dataJson['Company: Name'],
            watermark_images: task.watermark_images || dataJson.watermarkImages || [],
            videos: task.videos || dataJson.videos || [],
            virtual_tour: task.virtual_tour || dataJson.virtualTour,
            subitems: task.subitems || [],
            images: task.images || [],
          };
        });

        // Apply company filter in JavaScript
        if (company) {
          transformedTasks = transformedTasks.filter((task: any) => 
            task.company_name && task.company_name.toLowerCase().includes(company.toLowerCase())
          );
        }

        // IMPORTANT: Limit to prevent huge datasets - take only what we need
        const maxResults = Math.min(500, transformedTasks.length); // Never more than 500
        const limitedTasks = transformedTasks.slice(0, maxResults);
        
        // Apply pagination on the limited set
        const paginatedTasks = limitedTasks.slice(offset, offset + limit);

        console.log(`🔄 Fallback: Limited to ${maxResults} tasks, showing page ${page} (${paginatedTasks.length} items)`);

        return new Response(
          JSON.stringify({
            success: true,  
            tasks: paginatedTasks,
            total: maxResults, // Use limited count, not full count
            page: page,
            limit: limit,
            totalPages: Math.ceil(maxResults / limit),
            fallback: true // Indicate this is fallback mode
          }),
          { 
            status: 200,
            headers: { 'Content-Type': 'application/json', ...corsHeaders }
          }
        );
      }

      // New path - using paginated function
      const paginatedResult = result?.[0] || { tasks: [], total_count: 0 };
      
      // The tasks come as a JSON array, we need to parse it
      let tasks = [];
      if (paginatedResult.tasks && Array.isArray(paginatedResult.tasks)) {
        tasks = paginatedResult.tasks;
      } else {
        // If it's a JSON string, parse it
        tasks = JSON.parse(paginatedResult.tasks || '[]');
      }
      
      const totalCount = paginatedResult.total_count || 0;

      console.log(`✅ Paginated query successful: ${tasks.length} tasks returned, total: ${totalCount}`);

      // Transform tasks (company_name already included in SQL)
      const transformedTasks = tasks.map((task: any) => {
        const dataJson = task.data_json || {};
        return {
          ...task,
          company_name: task.company_name || dataJson.company?.name || dataJson['Company: Name'],
          watermark_images: task.watermark_images || dataJson.watermarkImages || [],
          videos: task.videos || dataJson.videos || [],
          virtual_tour: task.virtual_tour || dataJson.virtualTour,
          subitems: task.subitems || [],
          images: task.images || [],
        };
      });

      const totalPages = Math.ceil(totalCount / limit);
      
      console.log(`📦 Returning: ${transformedTasks.length} tasks, page ${page}/${totalPages}, total: ${totalCount}`);

      return new Response(
        JSON.stringify({
          success: true,  
          tasks: transformedTasks,
          total: totalCount,
          page: page,
          limit: limit,
          totalPages: totalPages
        }),
        { 
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } else if (action === 'companies') {
      // Get unique companies list from dedicated companies table
      console.log('🔍 Getting companies list from companies table...');
      
      try {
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

        console.log(`✅ Companies query successful: ${companies?.length || 0} companies found from companies table`);

        return new Response(
          JSON.stringify({ companies: companies || [] }),
          { 
            status: 200,
            headers: { 'Content-Type': 'application/json', ...corsHeaders }
          }
        );

      } catch (error) {
        console.error('❌ Companies table query failed:', error);
        return new Response(
          JSON.stringify({ companies: [] }),
          { 
            status: 200,
            headers: { 'Content-Type': 'application/json', ...corsHeaders }
          }
        );
      }

    } else if (action === 'stats') {
      // Get task statistics
      const { data: stats, error: statsError } = await supabaseClient
        .rpc('zp_get_task_stats');

      if (statsError) {
        throw new Error(`Stats query failed: ${statsError.message}`);
      }

      return new Response(
        JSON.stringify(stats || {}),
        { 
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } else if (action === 'update-status' && req.method === 'POST') {
      // Update task status
      const body = await req.json();
      const { task_id, status } = body;

      if (!task_id || !status) {
        return new Response(
          JSON.stringify({ success: false, error: 'task_id and status are required' }),
          { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }

      // Update task status using new RPC function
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

    } else if (action === 'complete' && req.method === 'POST') {
      // Complete a task
      const body = await req.json();
      const { task_id, task_type, zonaprop_url, completed_subitems } = body;

      if (!task_id || !task_type) {
        return new Response(
          JSON.stringify({ success: false, error: 'task_id and task_type are required' }),
          { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }

      // Try the existing zp_update_task_status function which should work
      const { data: updateResult, error: statusUpdateError } = await supabaseClient
        .rpc('zp_update_task_status', {
          p_task_id: task_id,
          p_status: 'DONE'
        });

      if (statusUpdateError) {
        throw new Error(`Task completion failed: ${statusUpdateError.message}`);
      }

      const result = [{ 
        success: true, 
        message: 'Task completed successfully',
        task_id: task_id,
        data: updateResult
      }];

      // Handle result properly - it might be an array from PostgreSQL function
      let taskResult = result;
      if (Array.isArray(result) && result.length > 0) {
        taskResult = result[0];
      }

      console.log(`📝 Task completion result:`, JSON.stringify(taskResult));

      if (!taskResult || !taskResult.success) {
        return new Response(
          JSON.stringify(taskResult || { success: false, error: 'No result returned' }),
          { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }

      return new Response(
        JSON.stringify(taskResult),
        { 
          status: 200,
          headers: { 'Content-Type': 'application/json', ...corsHeaders }
        }
      );

    } else if (action === 'bulk-complete' && req.method === 'POST') {
      // Bulk complete all tasks for an agency
      const body = await req.json();
      const { agencyName } = body;

      if (!agencyName || agencyName === 'all') {
        return new Response(
          JSON.stringify({ success: false, error: 'Agency name is required for bulk completion' }),
          { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
        );
      }

      try {
        // First, get all tasks for this agency that are not completed
        const { data: tasks, error: fetchError } = await supabaseClient.rpc('zp_get_tasks_with_details', {
          p_type: null,
          p_status: null,
          p_city: null,
          p_search: null
        });

        if (fetchError) {
          throw fetchError;
        }

        // Filter tasks for the specific agency and exclude already completed tasks
        let agencyTasks = [];
        if (tasks && tasks.length > 0) {
          agencyTasks = tasks.filter((task: any) => {
            const dataJson = task.data_json || {};
            const companyName = dataJson.company?.name || dataJson['Company: Name'] || 'Sin inmobiliaria';
            return companyName === agencyName && task.status !== 'DONE';
          });
        }

        if (agencyTasks.length === 0) {
          return new Response(
            JSON.stringify({ 
              success: true, 
              message: 'No incomplete tasks found for this agency',
              completed: 0,
              total: 0
            }),
            { 
              status: 200, 
              headers: { 'Content-Type': 'application/json', ...corsHeaders }
            }
          );
        }

        // Complete each task
        let completedCount = 0;
        const errors = [];

        for (const task of agencyTasks) {
          try {
            const { error: completeError } = await supabaseClient.rpc('zp_complete_task', {
              p_task_id: task.id,
              p_task_type: task.type,
              p_zonaprop_url: null,
              p_completed_subitems: null
            });

            if (completeError) {
              errors.push(`Task ${task.id}: ${completeError.message}`);
            } else {
              completedCount++;
            }
          } catch (err) {
            errors.push(`Task ${task.id}: ${(err as Error).message}`);
          }
        }

        return new Response(
          JSON.stringify({ 
            success: true, 
            message: `Bulk completion completed. ${completedCount} tasks completed successfully.`,
            completed: completedCount,
            total: agencyTasks.length,
            errors: errors.length > 0 ? errors : undefined
          }),
          { 
            status: 200, 
            headers: { 'Content-Type': 'application/json', ...corsHeaders }
          }
        );

      } catch (error) {
        console.error('Error in bulk completion:', error);
        return new Response(
          JSON.stringify({ 
            success: false, 
            error: `Bulk completion failed: ${(error as Error).message}` 
          }),
          { 
            status: 500, 
            headers: { 'Content-Type': 'application/json', ...corsHeaders }
          }
        );
      }

    } else {
      return new Response(
        JSON.stringify({ success: false, error: 'Invalid action or method' }),
        { status: 400, headers: { 'Content-Type': 'application/json', ...corsHeaders } }
      );
    }

  } catch (error) {
    console.error('Tasks API error:', error);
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