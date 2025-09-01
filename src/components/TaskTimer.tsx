import { useState, useEffect } from 'react';
import { Badge } from "@/components/ui/badge";
import { Clock } from "lucide-react";

interface TaskTimerProps {
  createdAt: string;
  status: 'PENDING' | 'IN_PROGRESS' | 'DONE';
}

export const TaskTimer = ({ createdAt, status }: TaskTimerProps) => {
  const [currentTime, setCurrentTime] = useState(new Date());

  // Update time every minute for real-time countdown
  useEffect(() => {
    const interval = setInterval(() => {
      setCurrentTime(new Date());
    }, 60000); // Update every minute

    return () => clearInterval(interval);
  }, []);

  const getSLAColor = (createdAt: string, status: string) => {
    if (status === 'DONE') return 'default';
    
    const now = currentTime;
    const startTime = new Date(createdAt);
    const hoursElapsed = (now.getTime() - startTime.getTime()) / (1000 * 60 * 60);
    const hoursRemaining = Math.max(0, 16 - hoursElapsed);
    
    if (hoursRemaining <= 0) return 'destructive';
    if (hoursRemaining <= 2) return 'destructive';
    if (hoursRemaining <= 6) return 'secondary';
    return 'default';
  };

  const getSLAText = (createdAt: string, status: string) => {
    if (status === 'DONE') return 'Completada';
    
    const now = currentTime;
    const startTime = new Date(createdAt);
    const hoursElapsed = (now.getTime() - startTime.getTime()) / (1000 * 60 * 60);
    const hoursRemaining = Math.max(0, 16 - hoursElapsed);
    
    if (hoursRemaining <= 0) return 'Vencido';
    if (hoursRemaining < 1) {
      const minutesRemaining = Math.floor((hoursRemaining * 60));
      return `${minutesRemaining}m`;
    }
    return `${Math.floor(hoursRemaining)}h`;
  };

  return (
    <Badge variant={getSLAColor(createdAt, status)} className="font-medium">
      <Clock className="h-3 w-3 mr-1" />
      {getSLAText(createdAt, status)}
    </Badge>
  );
};