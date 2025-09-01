-- Media Deduplication System
-- Prevents storing the same image URLs multiple times

-- Create a table to track unique media URLs with fast lookup
CREATE TABLE IF NOT EXISTS zp_sync.media_url_registry (
  id SERIAL PRIMARY KEY,
  url_hash TEXT NOT NULL UNIQUE, -- SHA256 of URL for fast comparison
  url TEXT NOT NULL,
  first_seen_at TIMESTAMP DEFAULT now(),
  last_seen_at TIMESTAMP DEFAULT now(),
  property_count INTEGER DEFAULT 1, -- How many properties use this URL
  is_active BOOLEAN DEFAULT true
);

-- Index for fast URL lookups
CREATE INDEX IF NOT EXISTS idx_media_url_registry_hash ON zp_sync.media_url_registry(url_hash);
CREATE INDEX IF NOT EXISTS idx_media_url_registry_active ON zp_sync.media_url_registry(is_active) WHERE is_active = true;

-- Function to get or create media URL entry
CREATE OR REPLACE FUNCTION zp_sync.register_media_url(p_url TEXT)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
  url_id INTEGER;
  url_hash_value TEXT;
BEGIN
  -- Calculate URL hash
  url_hash_value := encode(digest(p_url, 'sha256'), 'hex');
  
  -- Try to get existing URL
  SELECT id INTO url_id
  FROM zp_sync.media_url_registry
  WHERE url_hash = url_hash_value;
  
  IF url_id IS NULL THEN
    -- Insert new URL
    INSERT INTO zp_sync.media_url_registry (url_hash, url)
    VALUES (url_hash_value, p_url)
    RETURNING id INTO url_id;
  ELSE
    -- Update last seen timestamp
    UPDATE zp_sync.media_url_registry
    SET last_seen_at = now(),
        property_count = property_count + 1
    WHERE id = url_id;
  END IF;
  
  RETURN url_id;
END;
$$;

-- Optimized media table with deduplication
ALTER TABLE zp_sync.media ADD COLUMN IF NOT EXISTS url_hash TEXT;

-- Create index for URL hash lookups
CREATE INDEX IF NOT EXISTS idx_media_url_hash ON zp_sync.media(url_hash);

-- Function to check if media URL already exists for a property
CREATE OR REPLACE FUNCTION zp_sync.media_url_exists(
  p_property_id INTEGER,
  p_url TEXT
) RETURNS BOOLEAN
LANGUAGE plpgsql
AS $$
DECLARE
  url_hash_value TEXT;
BEGIN
  url_hash_value := encode(digest(p_url, 'sha256'), 'hex');
  
  RETURN EXISTS (
    SELECT 1 FROM zp_sync.media
    WHERE property_id = p_property_id
      AND url_hash = url_hash_value
  );
END;
$$;

-- Batch media deduplication for existing data
CREATE OR REPLACE FUNCTION zp_sync.deduplicate_existing_media()
RETURNS TABLE(
  total_media INTEGER,
  unique_urls INTEGER,
  duplicates_found INTEGER,
  space_saved_estimate TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
  total_count INTEGER;
  unique_count INTEGER;
  duplicate_count INTEGER;
BEGIN
  -- Count total media
  SELECT COUNT(*) INTO total_count FROM zp_sync.media;
  
  -- Count unique URLs
  SELECT COUNT(DISTINCT url) INTO unique_count FROM zp_sync.media;
  
  -- Calculate duplicates
  duplicate_count := total_count - unique_count;
  
  -- Update url_hash for existing records
  UPDATE zp_sync.media
  SET url_hash = encode(digest(url, 'sha256'), 'hex')
  WHERE url_hash IS NULL;
  
  -- Populate registry from existing media
  INSERT INTO zp_sync.media_url_registry (url_hash, url, property_count)
  SELECT 
    encode(digest(url, 'sha256'), 'hex'),
    url,
    COUNT(*)
  FROM zp_sync.media
  GROUP BY url
  ON CONFLICT (url_hash) DO UPDATE
  SET property_count = EXCLUDED.property_count,
      last_seen_at = now();
  
  RETURN QUERY SELECT 
    total_count,
    unique_count,
    duplicate_count,
    pg_size_pretty((duplicate_count * 1024)::bigint); -- Rough estimate
END;
$$;

-- Function to clean up duplicate media entries (keeps one per property-url combination)
CREATE OR REPLACE FUNCTION zp_sync.remove_duplicate_media()
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
  deleted_count INTEGER;
BEGIN
  -- Delete duplicates, keeping the one with lowest ID
  WITH duplicates AS (
    SELECT id,
           ROW_NUMBER() OVER (
             PARTITION BY property_id, url_hash 
             ORDER BY id
           ) as rn
    FROM zp_sync.media
    WHERE url_hash IS NOT NULL
  )
  DELETE FROM zp_sync.media
  WHERE id IN (
    SELECT id FROM duplicates WHERE rn > 1
  );
  
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  
  RAISE NOTICE 'Removed % duplicate media entries', deleted_count;
  
  RETURN deleted_count;
END;
$$;

-- Optimized stage_media insert that checks for duplicates
CREATE OR REPLACE FUNCTION zp_sync.zp_stage_media_deduplicated(p_rows jsonb)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  inserted_count INTEGER := 0;
  skipped_count INTEGER := 0;
  media_record jsonb;
  url_hash_value TEXT;
  property_id_value INTEGER;
BEGIN
  FOR media_record IN SELECT * FROM jsonb_array_elements(p_rows)
  LOOP
    -- Calculate URL hash
    url_hash_value := encode(digest((media_record->>'url')::text, 'sha256'), 'hex');
    
    -- Get property ID if it exists
    SELECT id INTO property_id_value
    FROM zp_sync.properties
    WHERE external_id = (media_record->>'external_property_id')::text
    LIMIT 1;
    
    -- Check if this URL already exists for this property
    IF property_id_value IS NOT NULL AND EXISTS (
      SELECT 1 FROM zp_sync.media
      WHERE property_id = property_id_value
        AND url_hash = url_hash_value
    ) THEN
      skipped_count := skipped_count + 1;
    ELSE
      -- Insert only if not duplicate
      INSERT INTO zp_sync.stage_media (
        run_id, external_property_id, media_type, url, order_index,
        is_blueprint_heuristic, metadata_json, created_at
      ) VALUES (
        (media_record->>'run_id')::uuid,
        (media_record->>'external_property_id')::text,
        (media_record->>'media_type')::text,
        (media_record->>'url')::text,
        (media_record->>'order_index')::integer,
        COALESCE((media_record->>'is_blueprint_heuristic')::boolean, false),
        (media_record->'metadata_json')::jsonb,
        now()
      );
      
      inserted_count := inserted_count + 1;
    END IF;
  END LOOP;
  
  RAISE NOTICE 'Media deduplication: % inserted, % skipped (duplicates)', 
    inserted_count, skipped_count;
  
  RETURN inserted_count;
END;
$$;

-- Add comment explaining the deduplication
COMMENT ON TABLE zp_sync.media_url_registry IS 
'Registry of unique media URLs to prevent duplication. 
Each URL is hashed for fast lookup and tracked with usage count.
This prevents the same image URL from being stored thousands of times.';