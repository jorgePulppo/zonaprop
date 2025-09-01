import { useState, useEffect } from 'react';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { 
  Mail, 
  Clock, 
  CheckCircle2, 
  XCircle,
  RefreshCw,
  Send,
  Copy
} from 'lucide-react';
import { supabase } from '@/integrations/supabase/client';
import { useToast } from '@/hooks/use-toast';

interface EmailNotification {
  id: string;
  notification_type: string;
  recipient_emails: string[];
  subject: string;
  message_preview: string;
  metadata_json: any;
  created_at: string;
  error_message?: string;
}

export const EmailNotifications = () => {
  const [notifications, setNotifications] = useState<EmailNotification[]>([]);
  const [loading, setLoading] = useState(true);
  const { toast } = useToast();

  const fetchNotifications = async () => {
    try {
      const { data, error } = await supabase
        .from('pending_notifications')
        .select('*')
        .order('created_at', { ascending: false })
        .limit(20);

      if (error) throw error;
      setNotifications(data || []);
    } catch (error) {
      console.error('Error fetching notifications:', error);
      toast({
        title: "Error",
        description: "No se pudieron cargar las notificaciones",
        variant: "destructive"
      });
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchNotifications();
  }, []);

  const copyToClipboard = (text: string) => {
    navigator.clipboard.writeText(text);
    toast({
      title: "Copiado",
      description: "Contenido copiado al portapapeles"
    });
  };

  const markAsSent = async (notificationId: string) => {
    try {
      const { error } = await supabase.rpc('mark_notification_sent', {
        p_notification_id: notificationId
      });

      if (error) throw error;

      toast({
        title: "Marcado como enviado",
        description: "La notificación ha sido marcada como enviada"
      });

      // Refresh notifications
      fetchNotifications();
    } catch (error) {
      console.error('Error marking as sent:', error);
      toast({
        title: "Error",
        description: "No se pudo marcar la notificación como enviada",
        variant: "destructive"
      });
    }
  };

  const formatDate = (dateString: string) => {
    return new Date(dateString).toLocaleString('es-AR', {
      timeZone: 'America/Argentina/Buenos_Aires',
      year: 'numeric',
      month: 'short',
      day: 'numeric',
      hour: '2-digit',
      minute: '2-digit'
    });
  };

  if (loading) {
    return (
      <Card>
        <CardContent className="flex items-center justify-center py-6">
          <RefreshCw className="h-6 w-6 animate-spin mr-2" />
          <span>Cargando notificaciones...</span>
        </CardContent>
      </Card>
    );
  }

  return (
    <Card>
      <CardHeader>
        <CardTitle className="flex items-center">
          <Mail className="h-5 w-5 mr-2" />
          Notificaciones de Email
        </CardTitle>
        <CardDescription>
          Notificaciones pendientes generadas automáticamente
        </CardDescription>
      </CardHeader>

      <CardContent className="space-y-4">
        {notifications.length === 0 ? (
          <div className="text-center py-8">
            <Mail className="h-12 w-12 mx-auto text-muted-foreground mb-4" />
            <h3 className="text-lg font-medium mb-2">Sin notificaciones pendientes</h3>
            <p className="text-muted-foreground">
              No hay notificaciones de email pendientes
            </p>
          </div>
        ) : (
          <div className="space-y-4">
            {notifications.map((notification) => (
              <div key={notification.id} className="border rounded-lg p-4 space-y-3">
                <div className="flex items-start justify-between">
                  <div className="flex-1">
                    <div className="font-medium flex items-center">
                      <Clock className="h-4 w-4 mr-2 text-orange-500" />
                      {notification.subject}
                    </div>
                    <div className="text-sm text-muted-foreground mt-1">
                      Para: {notification.recipient_emails ? notification.recipient_emails.join(', ') : 'Sin destinatarios'}
                    </div>
                    <div className="text-sm text-muted-foreground">
                      {formatDate(notification.created_at)}
                    </div>
                  </div>
                  <div className="flex items-center space-x-2">
                    <Badge variant="secondary">
                      <Clock className="h-3 w-3 mr-1" />
                      Pendiente
                    </Badge>
                  </div>
                </div>

                <div className="text-sm bg-gray-50 p-3 rounded border-l-4 border-blue-200">
                  {notification.message_preview}
                </div>

                {notification.metadata_json && (
                  <div className="text-xs text-muted-foreground">
                    <strong>Tareas:</strong> {notification.metadata_json.tasks_created} | 
                    <strong> Run ID:</strong> {notification.metadata_json.run_id?.slice(0, 8)}...
                  </div>
                )}

                <div className="flex items-center justify-between pt-2">
                  <div className="flex space-x-2">
                    <Button
                      size="sm"
                      variant="outline"
                      onClick={() => copyToClipboard(
                        `Para: ${notification.recipient_emails.join(', ')}\nAsunto: ${notification.subject}\n\nMensaje:\n${notification.message_preview.replace('...', '')}`
                      )}
                    >
                      <Copy className="h-4 w-4 mr-1" />
                      Copiar
                    </Button>
                  </div>
                  
                  <Button
                    size="sm"
                    onClick={() => markAsSent(notification.id)}
                  >
                    <CheckCircle2 className="h-4 w-4 mr-1" />
                    Marcar como Enviado
                  </Button>
                </div>
              </div>
            ))}
          </div>
        )}

        <div className="flex justify-between items-center pt-4 border-t">
          <p className="text-sm text-muted-foreground">
            {notifications.length} notificación{notifications.length !== 1 ? 'es' : ''} pendiente{notifications.length !== 1 ? 's' : ''}
          </p>
          <Button variant="outline" size="sm" onClick={fetchNotifications}>
            <RefreshCw className="h-4 w-4 mr-1" />
            Actualizar
          </Button>
        </div>
      </CardContent>
    </Card>
  );
};