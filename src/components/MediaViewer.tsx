import { useState } from "react";
import { Dialog, DialogContent, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { Label } from "@/components/ui/label";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { 
  Image, 
  Video, 
  Eye, 
  ExternalLink, 
  Download,
  Play,
  VolumeX 
} from "lucide-react";

interface MediaViewerProps {
  isOpen: boolean;
  onClose: () => void;
  propertyTitle: string;
  images?: Array<{
    url: string;
    media_type: string;
    order_index: number;
    is_blueprint_heuristic: boolean;
    metadata: any;
  }>;
  watermarkImages?: Array<{
    status: string;
    originalUrl: string;
    watermarkUrl: string;
    processedAt: string;
  }>;
  videos?: Array<{
    url: string;
    media_type?: string;
    order_index?: number;
    is_fallback?: boolean;
    video_source?: string;
    metadata?: any;
  }>;
  videoFallbackUrl?: string;
  videoFallbackAvailable?: boolean;
  virtualTour?: string;
  dataJson?: any;
}

export const MediaViewer = ({ 
  isOpen, 
  onClose, 
  propertyTitle, 
  images = [], 
  watermarkImages = [], 
  videos = [], 
  virtualTour,
  videoFallbackUrl,
  videoFallbackAvailable,
  dataJson = {}
}: MediaViewerProps) => {
  const [selectedImage, setSelectedImage] = useState<string | null>(null);

  // Consolidate all images
  const allImages = [
    ...(images || []).map(img => ({
      url: img.url,
      type: 'normalized',
      isBlueprint: img.is_blueprint_heuristic,
      order: img.order_index,
      metadata: img.metadata
    })),
    ...(watermarkImages || []).map((img, index) => ({
      url: img.watermarkUrl || img.originalUrl,
      type: 'watermark',
      isBlueprint: false,
      order: 1000 + index, // After normalized images
      metadata: { status: img.status, processedAt: img.processedAt }
    }))
  ].sort((a, b) => a.order - b.order);

  // Get marketing video
  const marketingVideo = dataJson?.marketing?.Video?.videoUrl ? {
    id: 'marketing',
    url: dataJson.marketing.Video.videoUrl,
    title: 'Video de Marketing',
    provider: 'Pulppo',
    description: 'Video promocional generado automáticamente'
  } : null;

  // Consolidate all videos with priority and fallback handling
  const allVideos = [
    // Original videos first (from videos array)
    ...(videos || []).filter(v => !v.is_fallback).map(video => ({
      ...video,
      title: `Video ${video.order_index || 1}`,
      provider: video.video_source || 'YouTube',
      description: video.metadata?.description || '',
      isFallback: false
    })),
    // Then legacy videos from dataJson
    ...(dataJson?.videos || []).map((video: any, index: number) => ({
      url: video.url || video,
      title: video.title || `Video ${index + 1}`,
      provider: video.provider || 'YouTube',  
      description: video.description || '',
      isFallback: false
    })),
    // Finally fallback videos
    ...(videos || []).filter(v => v.is_fallback).map(video => ({
      ...video,
      title: 'Video Promocional (Automático)',
      provider: video.video_source || 'Pulppo',
      description: 'Video generado automáticamente por falta de videos originales',
      isFallback: true
    })),
    // Marketing video as fallback if no other fallback exists
    ...(marketingVideo && !videoFallbackAvailable ? [{
      ...marketingVideo,
      isFallback: true,
      description: 'Video promocional generado automáticamente por falta de videos'
    }] : [])
  ];

  const totalMediaCount = allImages.length + allVideos.length + (virtualTour ? 1 : 0);

  return (
    <>
      <Dialog open={isOpen} onOpenChange={onClose}>
        <DialogContent className="max-w-6xl max-h-[90vh] overflow-y-auto">
          <DialogHeader>
            <DialogTitle className="flex items-center justify-between">
              <span className="flex items-center">
                <Image className="h-5 w-5 mr-2" />
                Medios de {propertyTitle}
              </span>
              <Badge variant="outline" className="text-sm">
                {totalMediaCount} elementos
              </Badge>
            </DialogTitle>
          </DialogHeader>

          <Tabs defaultValue="images" className="w-full">
            <TabsList className="grid w-full grid-cols-3">
              <TabsTrigger value="images" className="flex items-center gap-2">
                <Image className="h-4 w-4" />
                Imágenes ({allImages.length})
              </TabsTrigger>
              <TabsTrigger value="videos" className="flex items-center gap-2">
                <Video className="h-4 w-4" />
                Videos ({allVideos.length})
              </TabsTrigger>
              <TabsTrigger value="tour" className="flex items-center gap-2">
                <Eye className="h-4 w-4" />
                Tour Virtual {virtualTour ? '(1)' : '(0)'}
              </TabsTrigger>
            </TabsList>

            {/* IMÁGENES */}
            <TabsContent value="images" className="space-y-4">
              {allImages.length > 0 ? (
                <div className="space-y-6">
                  {/* Grid de imágenes */}
                  <div className="grid grid-cols-2 md:grid-cols-3 lg:grid-cols-4 gap-4">
                    {allImages.map((img, index) => (
                      <div key={index} className="relative group">
                        <div className="aspect-square overflow-hidden rounded-lg border">
                          <img
                            src={img.url}
                            alt={`Imagen ${index + 1}`}
                            className="w-full h-full object-cover cursor-pointer transition-all hover:scale-105"
                            onClick={() => setSelectedImage(img.url)}
                          />
                        </div>
                        
                        {/* Overlay con información */}
                        <div className="absolute inset-0 bg-black/0 group-hover:bg-black/30 transition-all rounded-lg flex items-center justify-center">
                          <Eye className="h-6 w-6 text-white opacity-0 group-hover:opacity-100 transition-opacity" />
                        </div>
                        
                        {/* Badges */}
                        <div className="absolute top-2 left-2 flex flex-col gap-1">
                          <Badge variant="secondary" className="text-xs bg-white/90 px-1.5 py-0.5">
                            #{index + 1}
                          </Badge>
                          {img.type === 'normalized' && (
                            <Badge variant="secondary" className="text-xs bg-blue-100 text-blue-700 px-1.5 py-0.5">
                              HD
                            </Badge>
                          )}
                          {img.type === 'watermark' && (
                            <Badge variant="secondary" className="text-xs bg-green-100 text-green-700 px-1.5 py-0.5">
                              WM
                            </Badge>
                          )}
                          {img.isBlueprint && (
                            <Badge variant="secondary" className="text-xs bg-orange-100 text-orange-700 px-1.5 py-0.5">
                              Plano
                            </Badge>
                          )}
                        </div>

                        {/* Botón de descarga */}
                        <div className="absolute top-2 right-2">
                          <Button
                            variant="secondary"
                            size="sm"
                            className="h-6 w-6 p-0 opacity-0 group-hover:opacity-100 transition-opacity"
                            onClick={(e) => {
                              e.stopPropagation();
                              window.open(img.url, '_blank');
                            }}
                          >
                            <ExternalLink className="h-3 w-3" />
                          </Button>
                        </div>
                      </div>
                    ))}
                  </div>

                  {/* Estadísticas */}
                  <Card>
                    <CardHeader className="pb-3">
                      <CardTitle className="text-base">Resumen de Imágenes</CardTitle>
                    </CardHeader>
                    <CardContent>
                      <div className="grid grid-cols-2 md:grid-cols-4 gap-4 text-sm">
                        <div className="text-center">
                          <div className="text-lg font-bold text-blue-600">
                            {images.length}
                          </div>
                          <div className="text-muted-foreground">Normalizadas</div>
                        </div>
                        <div className="text-center">
                          <div className="text-lg font-bold text-green-600">
                            {watermarkImages.length}
                          </div>
                          <div className="text-muted-foreground">Con Marca</div>
                        </div>
                        <div className="text-center">
                          <div className="text-lg font-bold text-orange-600">
                            {allImages.filter(img => img.isBlueprint).length}
                          </div>
                          <div className="text-muted-foreground">Planos</div>
                        </div>
                        <div className="text-center">
                          <div className="text-lg font-bold">
                            {allImages.length}
                          </div>
                          <div className="text-muted-foreground">Total</div>
                        </div>
                      </div>
                    </CardContent>
                  </Card>
                </div>
              ) : (
                <div className="text-center py-12 text-muted-foreground">
                  <Image className="h-12 w-12 mx-auto mb-4 opacity-50" />
                  <p>No hay imágenes disponibles</p>
                </div>
              )}
            </TabsContent>

            {/* VIDEOS */}
            <TabsContent value="videos" className="space-y-4">
              {allVideos.length > 0 ? (
                <div className="space-y-4">
                  {allVideos.map((video, index) => (
                    <Card key={index}>
                      <CardContent className="p-4">
                         <div className="flex items-center justify-between">
                           <div className="flex items-center space-x-4">
                             <div className={`p-3 rounded-lg flex-shrink-0 ${
                               video.isFallback ? 'bg-orange-100' : 'bg-red-100'
                             }`}>
                               <Video className={`h-6 w-6 ${
                                 video.isFallback ? 'text-orange-600' : 'text-red-600'
                               }`} />
                             </div>
                             <div className="flex-1">
                               <div className="flex items-center gap-2">
                                 <h3 className="font-medium">{video.title || `Video ${index + 1}`}</h3>
                                 {video.isFallback && (
                                   <Badge variant="secondary" className="text-xs bg-orange-100 text-orange-700">
                                     <VolumeX className="h-3 w-3 mr-1" />
                                     Fallback
                                   </Badge>
                                 )}
                               </div>
                               <div className="flex items-center space-x-3 text-sm text-muted-foreground mt-1">
                                 <span className="flex items-center">
                                   <Play className="h-3 w-3 mr-1" />
                                   {video.provider || 'YouTube'}
                                 </span>
                                 {video.id && (
                                   <span>ID: {video.id}</span>
                                 )}
                                 {video.description && (
                                   <span className="truncate max-w-xs">
                                     {video.description}
                                   </span>
                                 )}
                               </div>
                             </div>
                           </div>
                          <div className="flex space-x-2">
                            <Button variant="outline" size="sm" asChild>
                              <a href={video.url} target="_blank" rel="noopener noreferrer">
                                <ExternalLink className="h-4 w-4 mr-2" />
                                Ver Video
                              </a>
                            </Button>
                          </div>
                        </div>
                      </CardContent>
                    </Card>
                  ))}
                </div>
              ) : (
                <div className="text-center py-12 text-muted-foreground">
                  <Video className="h-12 w-12 mx-auto mb-4 opacity-50" />
                  <p>No hay videos disponibles</p>
                </div>
              )}
            </TabsContent>

            {/* TOUR VIRTUAL */}
            <TabsContent value="tour" className="space-y-4">
              {virtualTour ? (
                <Card>
                  <CardHeader>
                    <CardTitle className="flex items-center">
                      <Eye className="h-5 w-5 mr-2" />
                      Tour Virtual 360°
                    </CardTitle>
                  </CardHeader>
                  <CardContent>
                    <div className="space-y-4">
                      <div className="aspect-video bg-muted rounded-lg flex items-center justify-center">
                        <div className="text-center">
                          <Eye className="h-12 w-12 mx-auto mb-4 text-muted-foreground" />
                          <p className="text-muted-foreground mb-4">Tour virtual disponible</p>
                          <Button asChild>
                            <a href={virtualTour} target="_blank" rel="noopener noreferrer">
                              <ExternalLink className="h-4 w-4 mr-2" />
                              Abrir Tour Virtual
                            </a>
                          </Button>
                        </div>
                      </div>
                    </div>
                  </CardContent>
                </Card>
              ) : (
                <div className="text-center py-12 text-muted-foreground">
                  <Eye className="h-12 w-12 mx-auto mb-4 opacity-50" />
                  <p>No hay tour virtual disponible</p>
                </div>
              )}
            </TabsContent>
          </Tabs>
        </DialogContent>
      </Dialog>

      {/* Modal de imagen ampliada */}
      {selectedImage && (
        <Dialog open={!!selectedImage} onOpenChange={() => setSelectedImage(null)}>
          <DialogContent className="max-w-4xl max-h-[90vh] p-2">
            <div className="relative">
              <img
                src={selectedImage}
                alt="Imagen ampliada"
                className="w-full h-auto max-h-[80vh] object-contain rounded"
              />
              <Button
                variant="secondary"
                size="sm"
                className="absolute top-2 right-2"
                onClick={() => window.open(selectedImage, '_blank')}
              >
                <ExternalLink className="h-4 w-4" />
              </Button>
            </div>
          </DialogContent>
        </Dialog>
      )}
    </>
  );
};