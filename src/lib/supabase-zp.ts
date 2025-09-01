import { supabase } from "@/integrations/supabase/client";

// Task management service (Fase 3)
export const taskService = {
  async getTasks(filters: {
    company: string;
    taskType: string;
    search: string;
    status?: string;
    page?: number;
    limit?: number;
  }): Promise<{
    tasks: any[];
    total: number;
    page?: number;
    limit?: number;
    totalPages?: number;
  }> {
    const params = new URLSearchParams();
    params.append('action', 'list');
    
    if (filters.company !== 'all') params.append('company', filters.company);
    if (filters.taskType !== 'all') params.append('type', filters.taskType);
    if (filters.search.trim()) params.append('search', filters.search);
    if (filters.status && filters.status !== 'all') params.append('status', filters.status);
    if (filters.page) params.append('page', filters.page.toString());
    if (filters.limit) params.append('limit', filters.limit.toString());

    console.log(`🔍 Frontend calling: tasks-api?${params.toString()}`);

    const { data, error } = await supabase.functions.invoke(`tasks-api-simple?${params.toString()}`, {
      method: 'GET'
    });
    
    if (error) throw error;
    
    console.log(`📊 Frontend received: ${data?.tasks?.length || 0} tasks, total: ${data?.total}, pages: ${data?.totalPages}`);
    
    return data;
  },

  async getCompanies(): Promise<{
    companies: string[];
  }> {
    try {
      const params = new URLSearchParams();
      params.append('action', 'companies');

      const { data, error } = await supabase.functions.invoke(`tasks-api-simple?${params.toString()}`, {
        method: 'GET'
      });
      
      if (error) {
        console.warn('Companies endpoint failed, returning empty list:', error);
        return { companies: [] };
      }
      
      return data || { companies: [] };
    } catch (error) {
      console.warn('Companies service failed, returning empty list:', error);
      return { companies: [] };
    }
  },

  async getTaskStats(): Promise<{
    total: number;
    pending: number;
    in_progress: number;
    done: number;
    by_type: {
      publish: number;
      unpublish: number;
      update: number;
    };
    sla_breakdown: {
      green: number;
      yellow: number;
      red: number;
    };
  }> {
    const { data, error } = await supabase.functions.invoke('tasks-api-simple?action=stats', {
      method: 'GET'
    });
    
    if (error) throw error;
    return data;
  },

  async updateTaskStatus(taskId: string, status: 'PENDING' | 'IN_PROGRESS' | 'DONE'): Promise<void> {
    const { data, error } = await supabase.functions.invoke('tasks-api-simple?action=update-status', {
      method: 'POST',
      body: {
        task_id: taskId,
        status: status
      }
    });

    if (error) throw error;
    if (!data.success) throw new Error(data.error);
  },

  async completePublishTask(taskId: string, zonapropUrl: string): Promise<void> {
    const { data, error } = await supabase.functions.invoke('tasks-api?action=complete', {
      method: 'POST',
      body: {
        task_id: taskId,
        task_type: 'PUBLISH',
        zonaprop_url: zonapropUrl
      }
    });

    if (error) throw error;
    if (!data.success) throw new Error(data.error);
  },

  async completeUnpublishTask(taskId: string): Promise<void> {
    const { data, error } = await supabase.functions.invoke('tasks-api?action=complete', {
      method: 'POST',
      body: {
        task_id: taskId,
        task_type: 'UNPUBLISH'
      }
    });

    if (error) throw error;
    if (!data.success) throw new Error(data.error);
  },

  async completeUpdateTask(taskId: string, completedSubitems: string[]): Promise<void> {
    const { data, error } = await supabase.functions.invoke('tasks-api?action=complete', {
      method: 'POST',
      body: {
        task_id: taskId,
        task_type: 'UPDATE',
        completed_subitems: completedSubitems
      }
    });

    if (error) throw error;
    if (!data.success) throw new Error(data.error);
  },

  // Bulk complete all tasks for an agency
  async bulkCompleteAgencyTasks(agencyName: string) {
    const { data, error } = await supabase.functions.invoke('tasks-api?action=bulk-complete', {
      method: 'POST',
      body: { agencyName }
    });

    if (error) throw error;
    if (!data?.success) throw new Error(data?.error || 'Failed to bulk complete tasks');
    return data;
  }
};

// Tipos específicos para el esquema zp_sync
export interface SyncLock {
  id: string;
  is_locked: boolean;
  locked_at: string | null;
  locked_by: string | null;
  created_at: string;
  updated_at: string;
}

export interface SyncRun {
  id: string;
  started_at: string;
  ended_at: string | null;
  status: 'RUNNING' | 'COMPLETED' | 'FAILED' | 'CANCELLED';
  metrics_json: Record<string, any>;
  error_message: string | null;
  dry_run: boolean;
  total_processed: number;
  created_at: string;
}

export interface FieldDictionary {
  id: string;
  field_name: string;
  display_name: string;
  description: string;
  created_at: string;
}

export interface Agency {
  id: string;
  name: string;
  external_id: string | null;
  created_at: string;
  updated_at: string;
}

export interface Property {
  id: string;
  external_id: string;
  source: string;
  agency_id: string | null;
  data_json: Record<string, any>;
  hash_relevante: string | null;
  created_at: string;
  updated_at: string;
}

// Funciones para interactuar con las edge functions
export const syncLockService = {
  async acquireLock(lockedBy: string = 'system'): Promise<{ success: boolean; locked: boolean; message: string }> {
    const { data, error } = await supabase.functions.invoke('sync-lock', {
      body: { action: 'acquire', locked_by: lockedBy }
    });
    
    if (error) throw error;
    return data;
  },

  async releaseLock(): Promise<{ success: boolean; locked: boolean; message: string }> {
    const { data, error } = await supabase.functions.invoke('sync-lock', {
      body: { action: 'release' }
    });
    
    if (error) throw error;
    return data;
  },

  async getLockStatus(): Promise<{ success: boolean; locked: boolean; lock: SyncLock }> {
    const { data, error } = await supabase.functions.invoke('sync-lock', {
      body: { action: 'status' }
    });
    
    if (error) throw error;
    return data;
  }
};

export const pulppoService = {
  async healthCheck(): Promise<{ success: boolean; total_properties?: number; data_quality?: any }> {
    const { data, error } = await supabase.functions.invoke('pulppo-health-check');
    
    if (error) throw error;
    return data;
  },

  // NEW: Optimized import with differential sync (99% less data)
  async importPropertiesV3(options: {
    dry_run?: boolean;
    batch_size?: number;
    concurrency?: number;
    skip_unchanged?: boolean;
  } = {}): Promise<{
    success: boolean;
    run_id: string;
    dry_run: boolean;
    metrics: any;
    message: string;
  }> {
    const { data, error } = await supabase.functions.invoke('pulppo-import-v3', {
      body: {
        skip_unchanged: true, // Always use optimization
        ...options
      }
    });
    
    if (error) throw error;
    return data;
  },

  async importPropertiesV2(options: {
    dry_run?: boolean;
    batch_size?: number;
    concurrency?: number;
  } = {}): Promise<{
    success: boolean;
    run_id: string;
    dry_run: boolean;
    metrics: any;
    message: string;
  }> {
    const { data, error } = await supabase.functions.invoke('pulppo-import-v2', {
      body: options as any
    });
    
    if (error) throw error;
    return data;
  },

  async importProperties(options: {
    dry_run?: boolean;
    batch_size?: number;
    concurrency?: number;
  } = {}): Promise<{
    success: boolean;
    run_id: string;
    dry_run: boolean;
    metrics: any;
    message: string;
  }> {
    const { data, error } = await supabase.functions.invoke('pulppo-import', {
      body: options
    });
    
    if (error) throw error;
    return data;
  },

  async mergeToFinal(runId: string, force: boolean = false): Promise<{
    success: boolean;
    run_id: string;
    merge_results: any;
    task_results: any;
    message: string;
  }> {
    let lockAcquired = false;
    try {
      // 1) Adquirir lock lógico basado en tabla (no dependiente de sesión)
      if (force) {
        // Forzar liberación previa si quedó colgado
        await supabase.rpc('zp_sync_lock_release');
      }
      const { data: lockRaw, error: lockErr } = await supabase.rpc('zp_sync_lock_acquire', {
        p_locked_by: 'merge',
      });
      if (lockErr) throw lockErr;
      const lockData: any = lockRaw as any;
      if (!lockData?.success) {
        throw new Error(lockData?.message || 'El sistema está bloqueado por otro proceso');
      }
      lockAcquired = !!lockData?.locked;

      // 2) Ejecutar merge
      const { data: mergeData, error: mergeError } = await supabase.rpc(
        'zp_merge_staging_to_final',
        { p_run_id: runId }
      );
      if (mergeError) throw mergeError;
      const mergeResult = Array.isArray(mergeData) ? mergeData[0] : mergeData;
      if (!mergeResult) throw new Error('No se recibieron resultados del merge');

      // 3) Generar tareas (si falla, no romper el flujo principal)
      const { data: tasksData, error: tasksError } = await supabase.rpc(
        'zp_generate_tasks',
        { p_run_id: runId }
      );
      const taskResults = tasksError ? { error: tasksError.message } : tasksData;

      return {
        success: true,
        run_id: runId,
        merge_results: {
          new_properties: mergeResult.new_properties,
          updated_properties: mergeResult.updated_properties,
          unchanged_properties: mergeResult.unchanged_properties,
          total_processed: mergeResult.total_processed,
          new_media: mergeResult.new_media,
          processing_summary: mergeResult.processing_summary,
        },
        task_results: taskResults,
        message: `Merge completado: ${mergeResult.new_properties || 0} nuevas, ${mergeResult.updated_properties || 0} actualizadas` ,
      };
    } finally {
      if (lockAcquired) {
        try {
          await supabase.rpc('zp_sync_lock_release');
        } catch (_) {
          // noop
        }
      }
    }
  },

  // Bulk complete all tasks for a specific agency
  async bulkCompleteAgencyTasks(agencyName: string) {
    console.log('Bulk completing tasks for agency:', agencyName);
    
    try {
      const { data, error } = await supabase.functions.invoke('tasks-api', {
        body: { 
          action: 'bulk-complete',
          agency_name: agencyName
        }
      });

      if (error) {
        console.error('Bulk complete error:', error);
        throw new Error(error.message || 'Error al completar tareas en lote');
      }

      console.log('Bulk complete result:', data);
      return data;
    } catch (error) {
      console.error('Bulk complete failed:', error);
      throw error;
    }
  },

  // Generate tasks for the latest run or specific run_id
  async generateTasks(runId?: string): Promise<{
    success: boolean;
    tasks_created: number;
    tasks_merged: number;
    breakdown: { publish: number; unpublish: number; update: number };
    summary: string;
  }> {
    console.log('Generating tasks for run:', runId || 'latest');
    
    try {
      // If no runId provided, get the latest one
      let targetRunId = runId;
      if (!targetRunId) {
        const { data: latestRunId, error: runError } = await supabase.rpc('zp_get_latest_run_id');
        if (runError) throw runError;
        if (!latestRunId) throw new Error('No se encontró ningún run_id válido');
        targetRunId = latestRunId as string;
      }

      const { data, error } = await supabase.rpc('zp_generate_tasks', { 
        p_run_id: targetRunId 
      });

      if (error) {
        console.error('Generate tasks error:', error);
        throw new Error(error.message || 'Error al generar tareas');
      }

      console.log('Tasks generation completed:', data);
      const taskResult = data as any;
      
      return {
        success: taskResult?.success || true,
        tasks_created: taskResult?.tasks_created || 0,
        tasks_merged: taskResult?.tasks_merged || 0,
        breakdown: taskResult?.breakdown || { publish: 0, unpublish: 0, update: 0 },
        summary: taskResult?.summary || 'Tasks generated successfully'
      };
    } catch (error) {
      console.error('Generate tasks failed:', error);
      throw error;
    }
  },

  // Reset entire system - delete all data
  async resetSystem(): Promise<{
    success: boolean;
    message: string;
    deleted_rows: any;
    total_deleted: number;
    reset_at: string;
  }> {
    console.log('Starting system reset...');
    
    try {
      const { data, error } = await supabase.functions.invoke('system-reset');

      if (error) {
        console.error('System reset error:', error);
        throw new Error(error.message || 'Error al resetear el sistema');
      }

      console.log('System reset completed:', data);
      return data;
    } catch (error) {
      console.error('System reset failed:', error);
      throw error;
    }
  }
};


// Funciones simplificadas para consultar las tablas (Fase 0) - Legacy
// En siguientes fases se implementarán edge functions específicas
export const zpSyncService = {
  async getFieldDictionary(): Promise<FieldDictionary[]> {
    // Por ahora retornamos datos mock para Fase 0
    // En Fase 1 se implementará con edge function
    return [];
  },

  async getSyncRuns(limit: number = 10): Promise<SyncRun[]> {
    // Por ahora retornamos datos mock para Fase 0
    // En Fase 1 se implementará con edge function
    return [];
  },

  async getAgencies(): Promise<Agency[]> {
    // Por ahora retornamos datos mock para Fase 0
    // En Fase 1 se implementará con edge function
    return [];
  },

  async getProperties(limit: number = 50): Promise<Property[]> {
    // Por ahora retornamos datos mock para Fase 0
    // En Fase 1 se implementará con edge function
    return [];
  }
};