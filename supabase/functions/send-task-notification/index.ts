import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { EMAIL_CONFIG, EMAIL_SUBJECTS, getEmailRecipients } from './config.ts'

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
}

interface TaskNotificationData {
  tasks_created: number
  breakdown: {
    publish: number
    unpublish: number  
    update: number
  }
  run_id: string
  sync_timestamp: string
  email_recipients?: string[]
}

Deno.serve(async (req) => {
  // Handle CORS preflight requests
  if (req.method === 'OPTIONS') {
    return new Response(null, { headers: corsHeaders });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL')!
  const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
  const resendApiKey = Deno.env.get('RESEND_API_KEY')
  const supabase = createClient(supabaseUrl, supabaseServiceKey)

  try {
    console.log('📧 Starting task notification process...')
    
    const { tasks_created, breakdown, run_id, sync_timestamp, email_recipients }: TaskNotificationData = await req.json()
    
    // Skip if no tasks created
    if (tasks_created === 0) {
      console.log('✅ No tasks created, skipping notification')
      return new Response(JSON.stringify({ 
        success: true, 
        message: 'No tasks created, notification skipped' 
      }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    }

    console.log(`📧 Sending notification for ${tasks_created} new tasks`)
    
    // Get email recipients from config
    const recipients = getEmailRecipients(email_recipients)
    
    // Create email content
    const subject = EMAIL_SUBJECTS.TASKS_CREATED(tasks_created)
    const htmlContent = generateEmailTemplate({
      tasks_created,
      breakdown,
      run_id,
      sync_timestamp
    })
    
    // Send email using Resend (if API key available)
    if (resendApiKey) {
      console.log('📨 Sending via Resend...')
      
      const emailResponse = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${resendApiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: EMAIL_CONFIG.FROM_EMAIL,
          to: recipients,
          subject: subject,
          html: htmlContent,
        }),
      })

      if (!emailResponse.ok) {
        const error = await emailResponse.text()
        throw new Error(`Resend API error: ${error}`)
      }

      const emailResult = await emailResponse.json()
      console.log('✅ Email sent successfully via Resend:', emailResult.id)
      
      // Log notification in database
      await supabase.from('zp_sync.sync_logs').insert({
        status: 'notification_sent',
        sync_timestamp: new Date().toISOString(),
        sync_duration_ms: 0,
        notes: `Email notification sent for ${tasks_created} tasks to ${recipients.join(', ')}`,
        total_properties_fetched: 0,
        new_properties: 0,
        updated_properties: 0,
        properties_with_changes: 0
      })
      
      return new Response(JSON.stringify({
        success: true,
        message: `Email sent to ${recipients.length} recipients`,
        email_id: emailResult.id,
        tasks_notified: tasks_created
      }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
      
    } else {
      console.log('⚠️ No RESEND_API_KEY found, using console notification')
      
      // Fallback: Just log the notification (for development)
      console.log('📧 EMAIL NOTIFICATION:')
      console.log('To:', recipients.join(', '))
      console.log('Subject:', subject)
      console.log('Tasks:', tasks_created, breakdown)
      
      return new Response(JSON.stringify({
        success: true,
        message: 'Email notification logged (no API key configured)',
        tasks_notified: tasks_created,
        fallback: true
      }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      })
    }

  } catch (error) {
    console.error('❌ Task notification failed:', error)
    return new Response(JSON.stringify({
      success: false,
      error: error.message,
      timestamp: new Date().toISOString()
    }), {
      status: 500,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    })
  }
})

function generateEmailTemplate(data: {
  tasks_created: number
  breakdown: { publish: number, unpublish: number, update: number }
  run_id: string
  sync_timestamp: string
}): string {
  const { tasks_created, breakdown, run_id, sync_timestamp } = data
  
  return `
    <!DOCTYPE html>
    <html>
    <head>
      <meta charset="utf-8">
      <title>Nuevas Tareas Creadas</title>
      <style>
        body { font-family: Arial, sans-serif; margin: 0; padding: 20px; background-color: #f5f5f5; }
        .container { max-width: 600px; margin: 0 auto; background: white; padding: 30px; border-radius: 8px; box-shadow: 0 2px 10px rgba(0,0,0,0.1); }
        .header { text-align: center; margin-bottom: 30px; }
        .header h1 { color: #2563eb; margin: 0; }
        .stats { display: flex; justify-content: space-around; margin: 20px 0; }
        .stat { text-align: center; padding: 15px; background: #f8fafc; border-radius: 6px; flex: 1; margin: 0 5px; }
        .stat-number { font-size: 24px; font-weight: bold; color: #1e40af; }
        .stat-label { font-size: 12px; color: #64748b; text-transform: uppercase; margin-top: 5px; }
        .summary { background: #fef3c7; padding: 20px; border-radius: 6px; margin: 20px 0; border-left: 4px solid #f59e0b; }
        .details { margin-top: 30px; }
        .detail-row { display: flex; justify-content: space-between; padding: 8px 0; border-bottom: 1px solid #e2e8f0; }
        .footer { text-align: center; margin-top: 30px; color: #64748b; font-size: 12px; }
      </style>
    </head>
    <body>
      <div class="container">
        <div class="header">
          <h1>🔔 Nuevas Tareas Creadas</h1>
          <p>Se han generado <strong>${tasks_created}</strong> nuevas tareas de sincronización</p>
        </div>
        
        <div class="stats">
          <div class="stat">
            <div class="stat-number">${breakdown.publish}</div>
            <div class="stat-label">Publicar</div>
          </div>
          <div class="stat">
            <div class="stat-number">${breakdown.update}</div>
            <div class="stat-label">Actualizar</div>
          </div>
          <div class="stat">
            <div class="stat-number">${breakdown.unpublish}</div>
            <div class="stat-label">Despublicar</div>
          </div>
        </div>
        
        <div class="summary">
          <h3>📋 Resumen del Sync</h3>
          <p>Se procesaron cambios en propiedades que requieren atención manual. Las tareas han sido generadas automáticamente y están listas para ser procesadas.</p>
        </div>
        
        <div class="details">
          <h3>📊 Detalles</h3>
          <div class="detail-row">
            <span>Fecha/Hora:</span>
            <span>${new Date(sync_timestamp).toLocaleString('es-AR', { 
              timeZone: 'America/Argentina/Buenos_Aires',
              year: 'numeric',
              month: 'short', 
              day: 'numeric',
              hour: '2-digit',
              minute: '2-digit'
            })}</span>
          </div>
          <div class="detail-row">
            <span>Total Tareas:</span>
            <span><strong>${tasks_created}</strong></span>
          </div>
          <div class="detail-row">
            <span>Run ID:</span>
            <span style="font-family: monospace; font-size: 11px;">${run_id}</span>
          </div>
        </div>
        
        <div class="footer">
          <p>🤖 Notificación generada automáticamente por Pulppo Sync<br>
          Para ver las tareas, ingresa al dashboard de sincronización</p>
        </div>
      </div>
    </body>
    </html>
  `
}