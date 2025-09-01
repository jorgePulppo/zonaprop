-- Create a native email notification system within Supabase
-- This uses PostgreSQL functions and triggers to send notifications

-- First, create a notifications table to track what needs to be sent
CREATE TABLE IF NOT EXISTS zp_sync.email_notifications (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  notification_type TEXT NOT NULL, -- 'task_created', 'sync_error', etc.
  recipient_emails TEXT[] NOT NULL,
  subject TEXT NOT NULL,
  message_body TEXT NOT NULL,
  metadata_json JSONB DEFAULT '{}'::jsonb,
  status TEXT DEFAULT 'pending', -- 'pending', 'sent', 'failed'
  created_at TIMESTAMP WITH TIME ZONE DEFAULT now(),
  sent_at TIMESTAMP WITH TIME ZONE,
  error_message TEXT
);

-- Create indexes for performance
CREATE INDEX IF NOT EXISTS idx_email_notifications_status ON zp_sync.email_notifications(status);
CREATE INDEX IF NOT EXISTS idx_email_notifications_created_at ON zp_sync.email_notifications(created_at);

-- Function to create email notifications
CREATE OR REPLACE FUNCTION zp_sync.create_email_notification(
  p_notification_type TEXT,
  p_recipient_emails TEXT[],
  p_subject TEXT,
  p_message_body TEXT,
  p_metadata JSONB DEFAULT '{}'::jsonb
) RETURNS UUID AS $$
DECLARE
  notification_id UUID;
BEGIN
  INSERT INTO zp_sync.email_notifications (
    notification_type,
    recipient_emails,
    subject,
    message_body,
    metadata_json
  ) VALUES (
    p_notification_type,
    p_recipient_emails,
    p_subject,
    p_message_body,
    p_metadata
  ) RETURNING id INTO notification_id;
  
  -- Log the notification creation
  RAISE NOTICE 'Email notification created: % for % recipients', notification_id, array_length(p_recipient_emails, 1);
  
  RETURN notification_id;
END;
$$ LANGUAGE plpgsql;

-- Function to generate task notification content
CREATE OR REPLACE FUNCTION zp_sync.generate_task_notification_content(
  p_tasks_created INTEGER,
  p_breakdown JSONB,
  p_run_id UUID,
  p_sync_timestamp TIMESTAMP WITH TIME ZONE
) RETURNS TABLE(
  subject TEXT,
  message_body TEXT
) AS $$
DECLARE
  formatted_timestamp TEXT;
  publish_count INTEGER;
  update_count INTEGER;
  unpublish_count INTEGER;
BEGIN
  -- Extract breakdown counts
  publish_count := COALESCE((p_breakdown->>'publish')::INTEGER, 0);
  update_count := COALESCE((p_breakdown->>'update')::INTEGER, 0);
  unpublish_count := COALESCE((p_breakdown->>'unpublish')::INTEGER, 0);
  
  -- Format timestamp
  formatted_timestamp := to_char(p_sync_timestamp AT TIME ZONE 'America/Argentina/Buenos_Aires', 
                                'DD/MM/YYYY HH24:MI:SS "hs"');
  
  -- Generate subject
  subject := '🔔 Nuevas Tareas: ' || p_tasks_created || 
             CASE WHEN p_tasks_created = 1 THEN ' tarea creada' ELSE ' tareas creadas' END;
  
  -- Generate message body
  message_body := E'Se han generado ' || p_tasks_created || ' nuevas tareas de sincronización:\n\n' ||
                  '📊 RESUMEN:\n' ||
                  '• Publicar: ' || publish_count || ' tareas\n' ||
                  '• Actualizar: ' || update_count || ' tareas\n' ||
                  '• Despublicar: ' || unpublish_count || ' tareas\n\n' ||
                  '📅 Fecha/Hora: ' || formatted_timestamp || E'\n' ||
                  '🔍 Run ID: ' || p_run_id || E'\n\n' ||
                  '👉 Ingresa al dashboard para procesar las tareas.\n\n' ||
                  '🤖 Notificación automática de Pulppo Sync';
  
  RETURN QUERY SELECT subject, message_body;
END;
$$ LANGUAGE plpgsql;

-- Function that gets called after task generation to create notifications
CREATE OR REPLACE FUNCTION zp_sync.notify_tasks_created(
  p_tasks_created INTEGER,
  p_breakdown JSONB,
  p_run_id UUID,
  p_sync_timestamp TIMESTAMP WITH TIME ZONE DEFAULT now()
) RETURNS UUID AS $$
DECLARE
  notification_content RECORD;
  notification_id UUID;
  recipients TEXT[] := ARRAY['jorge@pulppo.com', 'admin@pulppo.com']; -- Change these emails
BEGIN
  -- Skip if no tasks created
  IF p_tasks_created = 0 THEN
    RAISE NOTICE 'No tasks created, skipping notification';
    RETURN NULL;
  END IF;
  
  -- Generate notification content
  SELECT * INTO notification_content 
  FROM zp_sync.generate_task_notification_content(
    p_tasks_created, 
    p_breakdown, 
    p_run_id, 
    p_sync_timestamp
  );
  
  -- Create the notification
  SELECT zp_sync.create_email_notification(
    'task_created',
    recipients,
    notification_content.subject,
    notification_content.message_body,
    jsonb_build_object(
      'tasks_created', p_tasks_created,
      'breakdown', p_breakdown,
      'run_id', p_run_id,
      'sync_timestamp', p_sync_timestamp
    )
  ) INTO notification_id;
  
  -- Log in sync_logs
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
    'notification_created',
    0,
    now(),
    'Email notification created for ' || p_tasks_created || ' tasks. Notification ID: ' || notification_id,
    0, 0, 0, 0
  );
  
  RETURN notification_id;
END;
$$ LANGUAGE plpgsql;

-- Create a view to easily see pending notifications
CREATE OR REPLACE VIEW public.pending_notifications AS
SELECT 
  id,
  notification_type,
  recipient_emails,
  subject,
  LEFT(message_body, 100) || '...' as message_preview,
  metadata_json,
  created_at,
  error_message
FROM zp_sync.email_notifications 
WHERE status = 'pending'
ORDER BY created_at DESC;

-- Grant permissions
GRANT SELECT ON public.pending_notifications TO anon;
GRANT SELECT ON public.pending_notifications TO authenticated;

-- Function to manually mark notifications as sent (for external email services)
CREATE OR REPLACE FUNCTION public.mark_notification_sent(
  p_notification_id UUID,
  p_error_message TEXT DEFAULT NULL
) RETURNS BOOLEAN AS $$
BEGIN
  UPDATE zp_sync.email_notifications 
  SET 
    status = CASE WHEN p_error_message IS NULL THEN 'sent' ELSE 'failed' END,
    sent_at = CASE WHEN p_error_message IS NULL THEN now() ELSE NULL END,
    error_message = p_error_message
  WHERE id = p_notification_id;
  
  RETURN FOUND;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Grant execute permissions
GRANT EXECUTE ON FUNCTION public.mark_notification_sent TO anon;
GRANT EXECUTE ON FUNCTION public.mark_notification_sent TO authenticated;

-- Create a function to integrate with the task generation
CREATE OR REPLACE FUNCTION public.zp_generate_tasks_with_notifications(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
DECLARE
  result RECORD;
  notification_id UUID;
BEGIN
  RAISE NOTICE 'Generating tasks with notifications for run_id: %', p_run_id;
  
  -- Generate tasks using the ultra liberal logic
  SELECT * INTO result FROM zp_sync.generate_tasks_for_changes_ultra_liberal(p_run_id);
  
  -- Create notification if tasks were created
  IF result.tasks_created > 0 THEN
    SELECT zp_sync.notify_tasks_created(
      result.tasks_created,
      jsonb_build_object(
        'publish', result.publish_tasks,
        'unpublish', result.unpublish_tasks, 
        'update', result.update_tasks
      ),
      p_run_id,
      now()
    ) INTO notification_id;
  END IF;
  
  RETURN jsonb_build_object(
    'success', true,
    'tasks_created', result.tasks_created,
    'tasks_merged', result.tasks_updated,
    'breakdown', jsonb_build_object(
      'publish', result.publish_tasks,
      'unpublish', result.unpublish_tasks, 
      'update', result.update_tasks
    ),
    'summary', result.summary,
    'method', 'ultra_liberal_with_notifications',
    'notification_id', notification_id
  );
END;
$$;

-- Update the main task generation function to use notifications
CREATE OR REPLACE FUNCTION public.zp_generate_tasks(p_run_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'zp_sync'
AS $$
BEGIN
  -- Use the new function with notifications
  RETURN public.zp_generate_tasks_with_notifications(p_run_id);
END;
$$;

-- Log the system creation
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes
) VALUES (
  'config_change',
  0,
  now(),
  'Created native email notification system with PostgreSQL functions and triggers'
);

COMMENT ON TABLE zp_sync.email_notifications IS 'Native email notification system - stores notifications to be sent';
COMMENT ON FUNCTION zp_sync.notify_tasks_created IS 'Creates email notifications when tasks are generated';
COMMENT ON VIEW public.pending_notifications IS 'Public view of pending email notifications';