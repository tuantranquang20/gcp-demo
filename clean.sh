#!/bin/bash
set -e

PROJECT_ID="terraform-gcp-450004"
REGION="asia-southeast1"
BUCKET_NAME="${PROJECT_ID}-busy-page"

echo "==================================="
echo "🗑️  Cleaning up demo resources"
echo "==================================="
echo ""
echo "⚠️  WARNING: This will delete all demo resources!"
echo "Project ID: $PROJECT_ID"
echo ""
read -p "Are you sure? (yes/no): " confirm

if [ "$confirm" != "yes" ]; then
    echo "Cleanup cancelled."
    exit 0
fi

echo ""
echo "Starting cleanup..."
echo ""

# 1. Delete Forwarding Rules
echo "🔌 Deleting forwarding rules..."
gcloud compute forwarding-rules delete demo-http-rule \
  --global \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Forwarding rule not found"

# 2. Delete Target Proxies
echo "🎯 Deleting target proxies..."
gcloud compute target-http-proxies delete demo-http-proxy \
  --global \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "HTTP proxy not found"

# 3. Delete URL Map
echo "🗺️  Deleting URL map..."
gcloud compute url-maps delete demo-lb \
  --global \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "URL map not found"

# 4. Delete Backend Buckets
echo "🪣 Deleting backend buckets..."
gcloud compute backend-buckets delete busy-bucket \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Backend bucket 'busy-bucket' not found"

gcloud compute backend-buckets delete error-bucket \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Backend bucket 'error-bucket' not found"

# 5. Delete Backend Services
echo "🔧 Deleting backend services..."
gcloud compute backend-services delete backend-api \
  --global \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Backend service 'backend-api' not found"

gcloud compute backend-services delete frontend-backend \
  --global \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Backend service 'frontend-backend' not found"

# 6. Delete Network Endpoint Groups (NEGs)
echo "🔗 Deleting network endpoint groups..."
gcloud compute network-endpoint-groups delete backend-neg \
  --region=$REGION \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Backend NEG not found"

gcloud compute network-endpoint-groups delete frontend-neg \
  --region=$REGION \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Frontend NEG not found"

# 7. Release Static IP
echo "🌍 Releasing static IP..."
gcloud compute addresses delete lb-demo-ip \
  --global \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Static IP not found"

# 8. Delete Cloud Storage Bucket
echo "📦 Deleting storage bucket..."
gcloud storage rm -r gs://${BUCKET_NAME} \
  --project=$PROJECT_ID \
  2>/dev/null || echo "Bucket not found"

# 9. Delete Cloud Run Services
echo "🏃 Deleting Cloud Run services..."
gcloud run services delete backend-service \
  --region=$REGION \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Backend service not found"

gcloud run services delete frontend-service \
  --region=$REGION \
  --project=$PROJECT_ID \
  --quiet \
  2>/dev/null || echo "Frontend service not found"

# 10. Clean up temporary files
echo "🧹 Cleaning up temporary files..."
rm -f /tmp/busy.html \
      /tmp/503.html \
      /tmp/urlmap.yaml \
      /tmp/urlmap-current.yaml \
      /tmp/urlmap-with-error.yaml \
      2>/dev/null || true

echo ""
echo "==================================="
echo "✅ Cleanup Complete!"
echo "==================================="
echo ""
echo "Deleted resources:"
echo "  ✓ Load Balancer (forwarding rule, proxy, URL map)"
echo "  ✓ Backend services and buckets"
echo "  ✓ Network endpoint groups"
echo "  ✓ Static IP address"
echo "  ✓ Cloud Storage bucket"
echo "  ✓ Cloud Run services (frontend, backend)"
echo "  ✓ Temporary files"
echo ""
echo "Project '$PROJECT_ID' is still active"
echo "==================================="
