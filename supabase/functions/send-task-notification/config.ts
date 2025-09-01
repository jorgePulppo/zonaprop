// Email notification configuration
export const EMAIL_CONFIG = {
  // Default email recipients (can be overridden)
  DEFAULT_RECIPIENTS: [
    'jorge@pulppo.com',    // Replace with actual email
    'admin@pulppo.com'     // Replace with actual email  
  ],
  
  // Email sender configuration
  FROM_EMAIL: 'Pulppo Sync <sync@pulppo.com>', // Replace with your domain
  
  // Notification thresholds
  NOTIFY_ON_TASKS: true,
  MIN_TASKS_FOR_NOTIFICATION: 1, // Send email if 1 or more tasks are created
  
  // Email template settings
  INCLUDE_TASK_DETAILS: true,
  INCLUDE_RUN_ID: true,
  TIMEZONE: 'America/Argentina/Buenos_Aires'
};

// Email templates
export const EMAIL_SUBJECTS = {
  TASKS_CREATED: (count: number) => `🔔 Nuevas Tareas Creadas: ${count} tarea${count > 1 ? 's' : ''}`,
  SYNC_ERROR: 'Error en Sincronización',
  DAILY_SUMMARY: 'Resumen Diario de Sincronización'
};

export const getEmailRecipients = (override?: string[]): string[] => {
  return override || EMAIL_CONFIG.DEFAULT_RECIPIENTS;
};