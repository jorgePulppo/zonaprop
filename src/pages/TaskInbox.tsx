import { useState, useEffect, useRef } from "react";
import { useQuery } from "@tanstack/react-query";
import { taskService, pulppoService } from "@/lib/supabase-zp";
import { supabase } from "@/integrations/supabase/client";
import { TaskCard } from "@/components/TaskCard";
import { TaskDetailModal } from "@/components/TaskDetailModal";
import { BulkCompleteModal } from "@/components/BulkCompleteModal";
import { AppHeader } from "@/components/AppHeader";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert";
import { 
  Pagination,
  PaginationContent,
  PaginationEllipsis,
  PaginationItem,
  PaginationLink,
  PaginationNext,
  PaginationPrevious,
} from "@/components/ui/pagination";
import { Separator } from "@/components/ui/separator";
import { 
  Clock, 
  AlertCircle, 
  CheckCircle2, 
  Search,
  Upload,
  Download,
  Edit,
  Filter,
  CheckSquare,
  Loader2
} from "lucide-react";
import { toast } from "sonner";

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
  
  // Property data (joined)
  property_title?: string;
  property_address?: string;
  property_city?: string;
  property_price?: number;
  property_currency?: string;
  property_operation_type?: string;
  property_internal_id?: string;
  company_name?: string;
  portal_url?: string;
}

interface TaskFilters {
  company: string;
  taskType: string;
  search: string;
}

const TaskInbox = () => {
  const [currentTime, setCurrentTime] = useState(new Date());
  const [filters, setFilters] = useState<TaskFilters>({
    company: 'all',
    taskType: 'all',
    search: ''
  });
  const [searchInput, setSearchInput] = useState('');
  const searchDebounceTimer = useRef<NodeJS.Timeout | null>(null);
  const [selectedTask, setSelectedTask] = useState<Task | null>(null);
  const [isDetailModalOpen, setIsDetailModalOpen] = useState(false);
  const [currentTab, setCurrentTab] = useState('PENDING');
  const [currentPage, setCurrentPage] = useState<{ [key: string]: number }>({
    PENDING: 1,
    IN_PROGRESS: 1,
    DONE: 1
  });
  const [isBulkCompleteModalOpen, setIsBulkCompleteModalOpen] = useState(false);
  const [bulkCompleteLoading, setBulkCompleteLoading] = useState(false);
  const [allCompanies, setAllCompanies] = useState<string[]>([]);
  
  const ITEMS_PER_PAGE = 10;

  // Update time every minute for real-time countdown
  useEffect(() => {
    const interval = setInterval(() => {
      setCurrentTime(new Date());
    }, 60000); // Update every minute

    return () => clearInterval(interval);
  }, []);

  // Fetch tasks with filters and pagination for current tab
  const { data: tasksData, isLoading, error, refetch } = useQuery({
    queryKey: ['tasks', filters, currentTab, currentPage[currentTab]],
    queryFn: () => taskService.getTasks({
      ...filters,
      status: currentTab,
      page: currentPage[currentTab],
      limit: ITEMS_PER_PAGE
    }),
    refetchInterval: false,
    refetchOnWindowFocus: false,
    refetchOnReconnect: false,
    staleTime: 30_000,
  });

  // Fetch task statistics
  const { data: statsData } = useQuery({
    queryKey: ['task-stats'],
    queryFn: () => taskService.getTaskStats(),
    refetchInterval: false,
    refetchOnWindowFocus: false,
    refetchOnReconnect: false,
    staleTime: 30_000,
  });

  const tasks = tasksData?.tasks || [];
  const totalCount = tasksData?.total || 0;
  const totalPages = tasksData?.totalPages || Math.ceil(totalCount / ITEMS_PER_PAGE);

  // Get companies from current tasks (simple approach)
  useEffect(() => {
    if (tasks && tasks.length > 0) {
      const companies = Array.from(
        new Set(tasks.map(t => t.company_name).filter(Boolean))
      ).sort();
      // Only update if we have more companies than before (avoid clearing the list)
      if (companies.length > 0 && companies.length >= allCompanies.length) {
        setAllCompanies(companies as string[]);
      }
    }
  }, [tasks]);

  // Load all companies once at startup using dedicated endpoint
  useEffect(() => {
    if (allCompanies.length === 0) {
      taskService.getCompanies().then(data => {
        if (data?.companies && data.companies.length > 0) {
          setAllCompanies(data.companies);
        }
      }).catch(console.error);
    }
  }, []);

  const handleFilterChange = (key: keyof TaskFilters, value: string) => {
    setFilters(prev => ({ ...prev, [key]: value }));
    // Reset pagination when filters change
    setCurrentPage({
      PENDING: 1,
      IN_PROGRESS: 1,
      DONE: 1
    });
  };

  const handleSearchInputChange = (value: string) => {
    setSearchInput(value);
    
    // Clear existing timer
    if (searchDebounceTimer.current) {
      clearTimeout(searchDebounceTimer.current);
    }
    
    // Set new timer for 3 seconds
    searchDebounceTimer.current = setTimeout(() => {
      handleFilterChange('search', value);
    }, 3000);
  };

  // Cleanup timer on unmount
  useEffect(() => {
    return () => {
      if (searchDebounceTimer.current) {
        clearTimeout(searchDebounceTimer.current);
      }
    };
  }, []);

  const handleTaskClick = async (task: Task) => {
    // Auto-transition to IN_PROGRESS when opening task detail
    if (task.status === 'PENDING') {
      try {
        await taskService.updateTaskStatus(task.id, 'IN_PROGRESS');
        // Update the task object before setting it
        const updatedTask = { ...task, status: 'IN_PROGRESS' as const };
        setSelectedTask(updatedTask);
        refetch(); // Refresh the task list
      } catch (error) {
        console.error('Error updating task status:', error);
        setSelectedTask(task); // Fallback to original task
      }
    } else {
      setSelectedTask(task);
    }
    setIsDetailModalOpen(true);
  };

  const handleBulkComplete = async () => {
    if (filters.company === 'all') return;
    
    setBulkCompleteLoading(true);
    try {
      const result = await taskService.bulkCompleteAgencyTasks(filters.company);
      toast.success(`Completadas ${result.completed} tareas para ${filters.company}`, {
        description: result.message
      });
      refetch(); // Refresh the task list
    } catch (error) {
      toast.error('Error al completar tareas', {
        description: (error as Error).message
      });
    } finally {
      setBulkCompleteLoading(false);
    }
  };

  const getAgencyIncompleteTasks = () => {
    if (filters.company === 'all') return [];
    return allTasks.filter(task => 
      task.company_name === filters.company && task.status !== 'DONE'
    );
  };


  const stats = statsData || {
    total: 0,
    pending: 0,
    in_progress: 0,
    done: 0,
    by_type: { publish: 0, unpublish: 0, update: 0 },
    sla_breakdown: { green: 0, yellow: 0, red: 0 }
  };

  // For display purposes - tasks are already paginated from backend
  const allTasks = tasks;

  // Simplified pagination info (data comes paginated from backend)
  const getPaginatedTasks = (status: string) => {
    if (status === currentTab) {
      return {
        tasks: tasks,
        totalPages: totalPages,
        totalItems: totalCount,
        currentPage: currentPage[status] || 1
      };
    }
    // For non-active tabs, return empty (will be loaded when tab is selected)
    return {
      tasks: [],
      totalPages: 0,
      totalItems: 0,
      currentPage: currentPage[status] || 1
    };
  };

  const handlePageChange = (status: string, page: number) => {
    setCurrentPage(prev => ({ ...prev, [status]: page }));
    // Refetch data with new page if it's the current tab
    if (status === currentTab) {
      refetch();
    }
  };

  const renderPagination = (status: string, pagination: ReturnType<typeof getPaginatedTasks>) => {
    if (pagination.totalPages <= 1) return null;

    const { currentPage: page, totalPages } = pagination;
    const maxVisiblePages = 5;
    
    let startPage = Math.max(1, page - Math.floor(maxVisiblePages / 2));
    let endPage = Math.min(totalPages, startPage + maxVisiblePages - 1);
    
    if (endPage - startPage + 1 < maxVisiblePages) {
      startPage = Math.max(1, endPage - maxVisiblePages + 1);
    }

    return (
      <div className="flex justify-center mt-4">
        <Pagination>
          <PaginationContent>
            {page > 1 && (
              <PaginationItem>
                <PaginationPrevious 
                  onClick={() => handlePageChange(status, page - 1)}
                  className="cursor-pointer"
                />
              </PaginationItem>
            )}
            
            {startPage > 1 && (
              <>
                <PaginationItem>
                  <PaginationLink 
                    onClick={() => handlePageChange(status, 1)}
                    className="cursor-pointer"
                  >
                    1
                  </PaginationLink>
                </PaginationItem>
                {startPage > 2 && (
                  <PaginationItem>
                    <PaginationEllipsis />
                  </PaginationItem>
                )}
              </>
            )}
            
            {Array.from({ length: endPage - startPage + 1 }, (_, i) => startPage + i).map((pageNum) => (
              <PaginationItem key={pageNum}>
                <PaginationLink
                  onClick={() => handlePageChange(status, pageNum)}
                  isActive={pageNum === page}
                  className="cursor-pointer"
                >
                  {pageNum}
                </PaginationLink>
              </PaginationItem>
            ))}
            
            {endPage < totalPages && (
              <>
                {endPage < totalPages - 1 && (
                  <PaginationItem>
                    <PaginationEllipsis />
                  </PaginationItem>
                )}
                <PaginationItem>
                  <PaginationLink 
                    onClick={() => handlePageChange(status, totalPages)}
                    className="cursor-pointer"
                  >
                    {totalPages}
                  </PaginationLink>
                </PaginationItem>
              </>
            )}
            
            {page < totalPages && (
              <PaginationItem>
                <PaginationNext 
                  onClick={() => handlePageChange(status, page + 1)}
                  className="cursor-pointer"
                />
              </PaginationItem>
            )}
          </PaginationContent>
        </Pagination>
      </div>
    );
  };

  return (
    <div className="min-h-screen bg-background">
      <AppHeader />
      
      <div className="container mx-auto py-4">
        <div className="flex items-center justify-between mb-3">
          <div>
            <h1 className="text-xl font-bold flex items-center gap-2">
              Task Inbox
            </h1>
          </div>
          <div className="flex items-center gap-2">
            <Button onClick={() => refetch()} variant="outline" size="sm">
              <Clock className="h-4 w-4 mr-2" />
              Actualizar
            </Button>
          </div>
        </div>


        {/* Dashboard Compacto en una fila */}
        <Card className="mb-3">
          <CardContent className="p-3">
            <div className="flex items-center justify-between">
              {/* Métricas principales */}
              <div className="flex items-center space-x-6">
                <div className="text-center">
                  <div className="text-2xl font-bold">{stats.total}</div>
                  <div className="text-xs text-muted-foreground">Total</div>
                </div>
                <Separator orientation="vertical" className="h-8" />
                <div className="text-center">
                  <div className="text-2xl font-bold text-orange-600">{stats.pending}</div>
                  <div className="text-xs text-muted-foreground">Pendientes</div>
                </div>
                <div className="text-center">
                  <div className="text-2xl font-bold text-blue-600">{stats.in_progress}</div>
                  <div className="text-xs text-muted-foreground">En Curso</div>
                </div>
                <div className="text-center">
                  <div className="text-2xl font-bold text-green-600">{stats.done}</div>
                  <div className="text-xs text-muted-foreground">Finalizadas</div>
                </div>
              </div>

              {/* SLA Performance */}
              <div className="flex items-center space-x-4">
                 <div className="text-center">
                   <div className="flex items-center justify-center mb-1">
                     <div className="w-2 h-2 rounded-full bg-green-500 mr-1"></div>
                     <span className="text-sm font-medium">{stats.sla_breakdown.green}</span>
                   </div>
                   <div className="text-xs text-muted-foreground">≤2h</div>
                 </div>
                 <div className="text-center">
                   <div className="flex items-center justify-center mb-1">
                     <div className="w-2 h-2 rounded-full bg-yellow-500 mr-1"></div>
                     <span className="text-sm font-medium">{stats.sla_breakdown.yellow}</span>
                   </div>
                   <div className="text-xs text-muted-foreground">2-6h</div>
                 </div>
                 <div className="text-center">
                   <div className="flex items-center justify-center mb-1">
                     <div className="w-2 h-2 rounded-full bg-red-500 mr-1"></div>
                     <span className="text-sm font-medium">{stats.sla_breakdown.red}</span>
                   </div>
                   <div className="text-xs text-muted-foreground">&gt;6h</div>
                 </div>
              </div>

              {/* Tipos de tarea compacto */}
              <div className="flex items-center space-x-4">
                <div className="text-center">
                  <div className="text-sm font-medium flex items-center">
                    <Upload className="h-3 w-3 mr-1" />
                    {stats.by_type.publish}
                  </div>
                  <div className="text-xs text-muted-foreground">Publicar</div>
                </div>
                <div className="text-center">
                  <div className="text-sm font-medium flex items-center">
                    <Download className="h-3 w-3 mr-1" />
                    {stats.by_type.unpublish}
                  </div>
                  <div className="text-xs text-muted-foreground">Despublicar</div>
                </div>
                <div className="text-center">
                  <div className="text-sm font-medium flex items-center">
                    <Edit className="h-3 w-3 mr-1" />
                    {stats.by_type.update}
                  </div>
                  <div className="text-xs text-muted-foreground">Actualizar</div>
                </div>
              </div>
            </div>
          </CardContent>
        </Card>

        {/* Filtros Rediseñados */}
        <Card className="mb-4">
          <CardContent className="p-4">
            <div className="flex flex-col gap-4">
              <div className="flex items-center gap-2">
                <Filter className="h-4 w-4 text-muted-foreground" />
                <span className="text-sm font-semibold">Filtros de Búsqueda</span>
              </div>
              
              <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                {/* Filtro por Inmobiliaria */}
                <div className="relative">
                  <label className="text-xs font-medium text-muted-foreground mb-2 block">
                    Inmobiliaria
                  </label>
                  <Select value={filters.company} onValueChange={(value) => handleFilterChange('company', value)} disabled={isLoading}>
                    <SelectTrigger className="h-9">
                      {isLoading && filters.company !== 'all' ? (
                        <div className="flex items-center gap-2">
                          <Loader2 className="h-3 w-3 animate-spin" />
                          <span>Filtrando...</span>
                        </div>
                      ) : (
                        <SelectValue placeholder="Seleccionar inmobiliaria" />
                      )}
                    </SelectTrigger>
                    <SelectContent>
                      <SelectItem value="all">
                        <div className="flex items-center gap-2">
                          <div className="w-2 h-2 rounded-full bg-muted-foreground"></div>
                          Todas las inmobiliarias
                        </div>
                      </SelectItem>
                      {allCompanies.map(company => (
                        <SelectItem key={company} value={company}>
                          <div className="flex items-center gap-2">
                            <div className="w-2 h-2 rounded-full bg-primary"></div>
                            {company}
                          </div>
                        </SelectItem>
                      ))}
                    </SelectContent>
                  </Select>
                </div>

                {/* Filtro por Tipo de Tarea */}
                <div className="relative">
                  <label className="text-xs font-medium text-muted-foreground mb-2 block">
                    Tipo de Tarea
                  </label>
                  <Select value={filters.taskType} onValueChange={(value) => handleFilterChange('taskType', value)} disabled={isLoading}>
                    <SelectTrigger className="h-9">
                      {isLoading && filters.taskType !== 'all' ? (
                        <div className="flex items-center gap-2">
                          <Loader2 className="h-3 w-3 animate-spin" />
                          <span>Filtrando...</span>
                        </div>
                      ) : (
                        <SelectValue placeholder="Seleccionar tipo" />
                      )}
                    </SelectTrigger>
                    <SelectContent>
                      <SelectItem value="all">
                        <div className="flex items-center gap-2">
                          <div className="w-2 h-2 rounded-full bg-muted-foreground"></div>
                          Todos los tipos
                        </div>
                      </SelectItem>
                      <SelectItem value="PUBLISH">
                        <div className="flex items-center gap-2">
                          <Upload className="h-3 w-3 text-green-600" />
                          Publicar
                        </div>
                      </SelectItem>
                      <SelectItem value="UNPUBLISH">
                        <div className="flex items-center gap-2">
                          <Download className="h-3 w-3 text-red-600" />
                          Despublicar
                        </div>
                      </SelectItem>
                      <SelectItem value="UPDATE">
                        <div className="flex items-center gap-2">
                          <Edit className="h-3 w-3 text-blue-600" />
                          Actualizar
                        </div>
                      </SelectItem>
                    </SelectContent>
                  </Select>
                </div>

                {/* Barra de Búsqueda */}
                <div>
                  <label className="text-xs font-medium text-muted-foreground mb-2 block">
                    Búsqueda
                  </label>
                  <div className="relative">
                    {isLoading ? (
                      <Loader2 className="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 animate-spin text-muted-foreground" />
                    ) : (
                      <Search className="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-muted-foreground" />
                    )}
                    <Input
                      placeholder="Título, dirección, ID..."
                      value={searchInput}
                      onChange={(e) => handleSearchInputChange(e.target.value)}
                      className="pl-10 h-9"
                      disabled={isLoading}
                    />
                  </div>
                </div>
              </div>

              {/* Botón para limpiar filtros y acción masiva */}
              {(filters.company !== 'all' || filters.taskType !== 'all' || filters.search) && (
                <div className="flex justify-between items-center pt-2 border-t">
                  <div className="text-xs text-muted-foreground">
                    {(() => {
                      const activeFilters = [];
                      if (filters.company !== 'all') activeFilters.push('inmobiliaria');
                      if (filters.taskType !== 'all') activeFilters.push('tipo de tarea');
                      if (filters.search) activeFilters.push('búsqueda');
                      return `Filtros activos: ${activeFilters.join(', ')}`;
                    })()}
                  </div>
                  <div className="flex items-center gap-2">
                    {/* Botón de completar todas las tareas para la inmobiliaria seleccionada */}
                    {filters.company !== 'all' && getAgencyIncompleteTasks().length > 0 && (
                      <Button 
                        variant="default" 
                        size="sm" 
                        onClick={() => setIsBulkCompleteModalOpen(true)}
                        disabled={bulkCompleteLoading}
                        className="h-auto py-2 px-3 text-xs"
                      >
                        <CheckSquare className="h-3 w-3 mr-1" />
                        Completar todas ({getAgencyIncompleteTasks().length})
                      </Button>
                    )}
                    <Button 
                      variant="ghost" 
                      size="sm" 
                      onClick={() => {
                        setFilters({
                          company: 'all',
                          taskType: 'all',
                          search: ''
                        });
                        setSearchInput('');
                        if (searchDebounceTimer.current) {
                          clearTimeout(searchDebounceTimer.current);
                        }
                      }}
                      className="h-auto p-1 text-xs"
                    >
                      Limpiar filtros
                    </Button>
                  </div>
                </div>
              )}
            </div>
          </CardContent>
        </Card>

        {/* Estado Tabs y Lista de Tareas */}
        <div className="space-y-3">
          {isLoading && (
            <div className="flex items-center justify-center py-8">
              <Loader2 className="h-8 w-8 animate-spin text-primary" />
              <span className="ml-2 text-muted-foreground">Cargando tareas...</span>
            </div>
          )}
          <div className="bg-background" style={{ opacity: isLoading ? 0.5 : 1 }}>
            <Tabs defaultValue="PENDING" className="w-full" value={currentTab} onValueChange={(value) => {
              setCurrentTab(value);
              // Trigger refetch for the new tab
              refetch();
            }}>
              <TabsList className="grid w-full grid-cols-3 h-9">
                <TabsTrigger value="PENDING" className="flex items-center gap-2 text-sm" disabled={isLoading}>
                  <Clock className="h-4 w-4" />
                  Pendientes {isLoading ? '...' : `(${stats.pending})`}
                </TabsTrigger>
                <TabsTrigger value="IN_PROGRESS" className="flex items-center gap-2 text-sm" disabled={isLoading}>
                  <AlertCircle className="h-4 w-4" />
                  En Curso {isLoading ? '...' : `(${stats.in_progress})`}
                </TabsTrigger>
                <TabsTrigger value="DONE" className="flex items-center gap-2 text-sm" disabled={isLoading}>
                  <CheckCircle2 className="h-4 w-4" />
                  Finalizadas {isLoading ? '...' : `(${stats.done})`}
                </TabsTrigger>
              </TabsList>

              <TabsContent value="PENDING" className="space-y-3 mt-4">
                <div className="flex justify-between items-center text-sm text-muted-foreground mb-3">
                  <span>Tareas que requieren acción inmediata</span>
                  <span>
                    {isLoading ? (
                      <Loader2 className="h-3 w-3 animate-spin inline" />
                    ) : (() => {
                      const pagination = getPaginatedTasks('PENDING');
                      return `${pagination.totalItems} tareas • Página ${pagination.currentPage} de ${pagination.totalPages}`;
                    })()}
                  </span>
                </div>
                {isLoading ? (
                  <div className="flex items-center justify-center py-8">
                    <Loader2 className="h-6 w-6 animate-spin text-muted-foreground" />
                  </div>
                ) : (() => {
                  const pagination = getPaginatedTasks('PENDING');
                  return pagination.tasks.length === 0 ? (
                    <div className="text-center py-8 text-muted-foreground">
                      <Clock className="h-12 w-12 mx-auto mb-4 opacity-50" />
                      <p>No hay tareas pendientes</p>
                    </div>
                  ) : (
                    <>
                      <div className="space-y-3">
                        {pagination.tasks.map((task) => (
                          <TaskCard key={task.id} task={task} onClick={() => handleTaskClick(task)} />
                        ))}
                      </div>
                      {renderPagination('PENDING', pagination)}
                    </>
                  );
                })()}
              </TabsContent>

              <TabsContent value="IN_PROGRESS" className="space-y-3 mt-4">
                <div className="flex justify-between items-center text-sm text-muted-foreground mb-3">
                  <span>Tareas actualmente en proceso</span>
                  <span>
                    {isLoading ? (
                      <Loader2 className="h-3 w-3 animate-spin inline" />
                    ) : (() => {
                      const pagination = getPaginatedTasks('IN_PROGRESS');
                      return `${pagination.totalItems} tareas • Página ${pagination.currentPage} de ${pagination.totalPages}`;
                    })()}
                  </span>
                </div>
                {isLoading ? (
                  <div className="flex items-center justify-center py-8">
                    <Loader2 className="h-6 w-6 animate-spin text-muted-foreground" />
                  </div>
                ) : (() => {
                  const pagination = getPaginatedTasks('IN_PROGRESS');
                  return pagination.tasks.length === 0 ? (
                    <div className="text-center py-8 text-muted-foreground">
                      <AlertCircle className="h-12 w-12 mx-auto mb-4 opacity-50" />
                      <p>No hay tareas en curso</p>
                    </div>
                  ) : (
                    <>
                      <div className="space-y-3">
                        {pagination.tasks.map((task) => (
                          <TaskCard key={task.id} task={task} onClick={() => handleTaskClick(task)} />
                        ))}
                      </div>
                      {renderPagination('IN_PROGRESS', pagination)}
                    </>
                  );
                })()}
              </TabsContent>

              <TabsContent value="DONE" className="space-y-3 mt-4">
                <div className="flex justify-between items-center text-sm text-muted-foreground mb-3">
                  <span>Tareas completadas exitosamente</span>
                  <span>
                    {isLoading ? (
                      <Loader2 className="h-3 w-3 animate-spin inline" />
                    ) : (() => {
                      const pagination = getPaginatedTasks('DONE');
                      return `${pagination.totalItems} tareas • Página ${pagination.currentPage} de ${pagination.totalPages}`;
                    })()}
                  </span>
                </div>
                {isLoading ? (
                  <div className="flex items-center justify-center py-8">
                    <Loader2 className="h-6 w-6 animate-spin text-muted-foreground" />
                  </div>
                ) : (() => {
                  const pagination = getPaginatedTasks('DONE');
                  return pagination.tasks.length === 0 ? (
                    <div className="text-center py-8 text-muted-foreground">
                      <CheckCircle2 className="h-12 w-12 mx-auto mb-4 opacity-50" />
                      <p>No hay tareas finalizadas</p>
                    </div>
                  ) : (
                    <>
                      <div className="space-y-3">
                        {pagination.tasks.map((task) => (
                          <TaskCard key={task.id} task={task} onClick={() => handleTaskClick(task)} />
                        ))}
                      </div>
                      {renderPagination('DONE', pagination)}
                    </>
                  );
                })()}
              </TabsContent>
            </Tabs>
          </div>
        </div>
      </div>

      {/* Task Detail Modal */}
      <TaskDetailModal 
        task={selectedTask}
        isOpen={isDetailModalOpen}
        onClose={() => {
          setIsDetailModalOpen(false);
          setSelectedTask(null);
        }}
        onTaskUpdate={() => {
          refetch();
          setIsDetailModalOpen(false);
          setSelectedTask(null);
        }}
      />

      <BulkCompleteModal
        isOpen={isBulkCompleteModalOpen}
        onClose={() => setIsBulkCompleteModalOpen(false)}
        onConfirm={handleBulkComplete}
        agencyName={filters.company}
        tasks={getAgencyIncompleteTasks()}
        isLoading={bulkCompleteLoading}
      />
    </div>
  );
};

export default TaskInbox;