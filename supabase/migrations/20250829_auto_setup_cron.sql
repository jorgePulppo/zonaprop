-- Auto-setup cron job on database startup
-- This will ensure the cron job always exists without manual intervention

-- First, remove any existing job
DO $$
BEGIN
    BEGIN
        PERFORM cron.unschedule('pulppo_sync_every_minute');
    EXCEPTION
        WHEN OTHERS THEN
            NULL; -- Ignore if job doesn't exist
    END;
END $$;

-- Create the cron job immediately
SELECT cron.schedule(
    'pulppo_sync_every_minute',
    '* * * * *',
    $cron$SELECT net.http_post(
        url := 'https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
        headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3FsenlkeHdwd2ppcGN0emxqbiIsInJvbGUiOiJzZXJ2aWNlX3JvbGUiLCJpYXQiOjE3MjQ4NTU5MjcsImV4cCI6MjA0MDQzMTkyN30.r23YFx2ZT-KpLSaxeEwqXYE1YrQkGUmNaOuSUGGVNt0"}'::jsonb,
        body := '{"action": "full_sync"}'::jsonb
    );$cron$
);

-- Create a function that ensures the cron job exists
CREATE OR REPLACE FUNCTION ensure_sync_cron_job()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    job_exists boolean := false;
BEGIN
    -- Check if the job exists
    SELECT EXISTS(
        SELECT 1 FROM cron.job 
        WHERE jobname = 'pulppo_sync_every_minute' AND active = true
    ) INTO job_exists;
    
    -- If job doesn't exist, create it
    IF NOT job_exists THEN
        -- Remove any inactive job first
        BEGIN
            PERFORM cron.unschedule('pulppo_sync_every_minute');
        EXCEPTION
            WHEN OTHERS THEN NULL;
        END;
        
        -- Create the job
        PERFORM cron.schedule(
            'pulppo_sync_every_minute',
            '* * * * *',
            $job$SELECT net.http_post(
                url := 'https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
                headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3FsenlkeHdwd2ppcGN0emxqbiIsInJvbGUiOiJzZXJ2aWNlX3JvbGUiLCJpYXQiOjE3MjQ4NTU5MjcsImV4cCI6MjA0MDQzMTkyN30.r23YFx2ZT-KpLSaxeEwqXYE1YrQkGUmNaOuSUGGVNt0"}'::jsonb,
                body := '{"action": "full_sync"}'::jsonb
            );$job$
        );
        
        RAISE NOTICE 'Sync cron job recreated successfully';
    ELSE
        RAISE NOTICE 'Sync cron job already exists and is active';
    END IF;
END;
$$;

-- Create a table to track cron job heartbeat
CREATE TABLE IF NOT EXISTS zp_sync.cron_heartbeat (
    id SERIAL PRIMARY KEY,
    last_check TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    job_status TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Create a trigger function that runs periodically to ensure cron job exists
CREATE OR REPLACE FUNCTION check_and_ensure_cron()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    -- Only check every 5 minutes to avoid overhead
    IF (SELECT EXTRACT(EPOCH FROM (NOW() - MAX(last_check))) FROM zp_sync.cron_heartbeat) > 300 OR 
       (SELECT COUNT(*) FROM zp_sync.cron_heartbeat) = 0 THEN
        
        PERFORM ensure_sync_cron_job();
        
        INSERT INTO zp_sync.cron_heartbeat (last_check, job_status) 
        VALUES (NOW(), 'checked');
    END IF;
    
    RETURN NEW;
END;
$$;

-- Create trigger on sync_logs table to automatically ensure cron job exists
DROP TRIGGER IF EXISTS ensure_cron_trigger ON zp_sync.sync_logs;
CREATE TRIGGER ensure_cron_trigger
    AFTER INSERT ON zp_sync.sync_logs
    FOR EACH ROW
    EXECUTE FUNCTION check_and_ensure_cron();

-- Verify the job was created
SELECT 
    jobname,
    schedule,
    active,
    jobid
FROM cron.job
WHERE jobname = 'pulppo_sync_every_minute';

-- Test the ensure function
SELECT ensure_sync_cron_job();

-- Log this migration
INSERT INTO zp_sync.sync_logs (
    status,
    sync_duration_ms,
    sync_timestamp,
    notes,
    total_properties_fetched,
    new_properties,
    updated_properties,
    properties_with_changes
) VALUES (
    'cron_setup',
    0,
    NOW(),
    'Auto-setup cron job migration executed - sync should run every minute automatically',
    0,
    0,
    0,
    0
);