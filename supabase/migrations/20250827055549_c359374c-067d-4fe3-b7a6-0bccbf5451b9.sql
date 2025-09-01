-- Create media table in zp_sync schema
CREATE TABLE IF NOT EXISTS zp_sync.media (
  id uuid NOT NULL DEFAULT gen_random_uuid() PRIMARY KEY,
  property_id uuid NOT NULL,
  media_type text NOT NULL CHECK (media_type IN ('image', 'video', 'document')),
  url text NOT NULL,
  order_index integer DEFAULT 0,
  is_blueprint_heuristic boolean DEFAULT false,
  metadata_json jsonb,
  created_at timestamp with time zone NOT NULL DEFAULT now(),
  updated_at timestamp with time zone NOT NULL DEFAULT now()
);

-- Create index for performance
CREATE INDEX IF NOT EXISTS idx_media_property_id ON zp_sync.media(property_id);
CREATE INDEX IF NOT EXISTS idx_media_type ON zp_sync.media(media_type);
CREATE INDEX IF NOT EXISTS idx_media_order ON zp_sync.media(property_id, order_index);

-- Add foreign key constraint to properties table
ALTER TABLE zp_sync.media 
ADD CONSTRAINT fk_media_property 
FOREIGN KEY (property_id) REFERENCES zp_sync.properties(id) ON DELETE CASCADE;