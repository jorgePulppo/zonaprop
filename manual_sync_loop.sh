#!/bin/bash
# Temporary script to run sync every minute until cron is fixed

echo "Starting manual sync loop - running every minute"
while true; do
    echo "$(date): Triggering sync..."
    curl -s -X POST "https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler" \
      -H "Authorization: Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3FsenlkeHdwd2ppcGN0emxqbiIsInJvbGUiOiJzZXJ2aWNlX3JvbGUiLCJpYXQiOjE3MjQ4NTU5MjcsImV4cCI6MjA0MDQzMTkyN30.r23YFx2ZT-KpLSaxeEwqXYE1YrQkGUmNaOuSUGGVNt0" \
      -H "Content-Type: application/json" \
      -d '{"action": "full_sync"}' | jq '.success // false'
    
    echo "Waiting 60 seconds..."
    sleep 60
done