-- Configurar cron job para sincronización automática cada 10 minutos

-- Crear función que llama a la Edge Function de auto-sync
CREATE OR REPLACE FUNCTION trigger_auto_sync()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  -- Llamar a la función SQL directamente (más eficiente que HTTP)
  PERFORM auto_sync_every_10_minutes();
EXCEPTION
  WHEN OTHERS THEN
    -- Log del error en caso de fallo
    INSERT INTO public.sync_logs (level, message, component, data)
    VALUES (
      'error', 
      'Error en cron job de auto-sync: ' || SQLERRM,
      'auto-sync-cron',
      jsonb_build_object('error', SQLERRM, 'sqlstate', SQLSTATE)
    );
END;
$$;

-- Configurar el cron job para ejecutar cada 10 minutos
-- Nota: Supabase usa pg_cron para jobs programados
SELECT cron.schedule(
  'auto-sync-every-10-minutes',
  '*/10 * * * *',  -- Cada 10 minutos
  'SELECT trigger_auto_sync();'
);

-- Log de configuración
INSERT INTO public.sync_logs (level, message, component, data)
VALUES (
  'info', 
  'Cron job configurado: sincronización automática cada 10 minutos',
  'cron-setup',
  jsonb_build_object(
    'schedule', '*/10 * * * *',
    'function', 'trigger_auto_sync',
    'setup_time', NOW()
  )
);