import { Badge } from "@/components/ui/badge";
import { Card, CardContent } from "@/components/ui/card";
import { TaskTimer } from "@/components/TaskTimer";
import { 
  Upload, 
  Download, 
  Edit,
  Building2,
  MapPin,
  Calendar,
  DollarSign
} from "lucide-react";

interface Task {
  id: string;
  property_id: string;
  type: 'PUBLISH' | 'UNPUBLISH' | 'UPDATE';
  status: 'PENDING' | 'IN_PROGRESS' | 'DONE';
  priority_score: number;
  sla_deadline: string;
  created_at: string;
  updated_at: string;
  metadata_json: any;
  
  property_title?: string;
  property_address?: string;
  property_city?: string;
  property_price?: number;
  property_currency?: string;
  property_operation_type?: string;
  property_internal_id?: string;
  company_name?: string;
}

interface TaskCardProps {
  task: Task;
  onClick: () => void;
}

export const TaskCard = ({ task, onClick }: TaskCardProps) => {
  const getTaskIcon = (type: string) => {
    switch (type) {
      case 'PUBLISH': return <Upload className="h-4 w-4" />;
      case 'UNPUBLISH': return <Download className="h-4 w-4" />; 
      case 'UPDATE': return <Edit className="h-4 w-4" />;
      default: return <Upload className="h-4 w-4" />;
    }
  };

  const getTaskTypeColor = (type: string) => {
    switch (type) {
      case 'PUBLISH': return 'bg-task-publish text-task-publish-foreground border-task-publish-border';
      case 'UNPUBLISH': return 'bg-task-unpublish text-task-unpublish-foreground border-task-unpublish-border';
      case 'UPDATE': return 'bg-task-update text-task-update-foreground border-task-update-border';
      default: return 'bg-muted text-muted-foreground border-border';
    }
  };

  const getTaskCardColor = (type: string, status: string) => {
    if (status === 'DONE') return 'border-l-4 border-l-task-done-border bg-task-done-bg/60';
    
    switch (type) {
      case 'PUBLISH': return 'border-l-4 border-l-task-publish-border bg-task-publish-bg/60';
      case 'UNPUBLISH': return 'border-l-4 border-l-task-unpublish-border bg-task-unpublish-bg/60';
      case 'UPDATE': return 'border-l-4 border-l-task-update-border bg-task-update-bg/60';
      default: return 'border-l-4 border-l-border bg-muted/30';
    }
  };

  return (
    <Card 
      className={`cursor-pointer hover:shadow-md transition-all duration-200 hover:scale-[1.02] ${getTaskCardColor(task.type, task.status)}`}
      onClick={onClick}
    >
      <CardContent className="p-5">
        <div className="space-y-4">
          {/* Header con badges principales */}
          <div className="flex items-center justify-between">
            <div className="flex items-center space-x-2">
              <Badge className={`flex items-center space-x-1 font-medium border ${getTaskTypeColor(task.type)}`}>
                {getTaskIcon(task.type)}
                <span>{task.type}</span>
              </Badge>
              <TaskTimer createdAt={task.created_at} status={task.status} />
            </div>
            <Badge variant="outline" className="text-xs">
              {task.status}
            </Badge>
          </div>

          {/* Información principal de la propiedad */}
          <div className="space-y-2">
            <h3 className="font-semibold text-base leading-tight">
              {task.property_title || 'Sin título'}
            </h3>
            
            <div className="grid grid-cols-1 lg:grid-cols-2 gap-2 text-sm text-muted-foreground">
              {task.property_address && (
                <div className="flex items-center space-x-2">
                  <MapPin className="h-4 w-4 flex-shrink-0" />
                  <span className="truncate">
                    {task.property_address}, {task.property_city}
                  </span>
                </div>
              )}
              
              {task.company_name && (
                <div className="flex items-center space-x-2">
                  <Building2 className="h-4 w-4 flex-shrink-0" />
                  <span className="truncate">{task.company_name}</span>
                </div>
              )}
            </div>
          </div>

          {/* Información secundaria en grid */}
          <div className="flex items-center justify-between text-sm">
            <div className="flex items-center space-x-4">
              {task.property_price && (
                <div className="flex items-center space-x-1">
                  <DollarSign className="h-3 w-3 text-muted-foreground" />
                  <span className="font-medium">
                    {task.property_currency} {task.property_price.toLocaleString()}
                  </span>
                </div>
              )}
              
              {task.property_internal_id && (
                <span className="text-muted-foreground">
                  ID: {task.property_internal_id}
                </span>
              )}
            </div>
            
            <div className="flex items-center text-xs text-muted-foreground">
              <Calendar className="h-3 w-3 mr-1" />
              {new Date(task.created_at).toLocaleDateString('es-AR')}
            </div>
          </div>
        </div>
      </CardContent>
    </Card>
  );
};