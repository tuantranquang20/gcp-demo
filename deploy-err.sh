#!/bin/bash
set -e

PROJECT_ID="terraform-gcp-450004"
REGION="asia-southeast1"
BUCKET_NAME="${PROJECT_ID}-busy-page"

echo "==================================="
echo "Adding Custom Error Response"
echo "==================================="

# 1. Export URL map hiện tại
echo "📥 Exporting current URL map..."
gcloud compute url-maps export demo-lb \
  --destination=/tmp/urlmap-current.yaml \
  --global \
  --project=$PROJECT_ID

echo "Current URL map backed up to /tmp/urlmap-current.yaml"

# 2. Tạo URL map mới với Custom Error Response
echo "🗺️  Creating URL map with Custom Error Response..."
cat > /tmp/urlmap-with-error.yaml << EOF
name: demo-lb
defaultService: https://www.googleapis.com/compute/v1/projects/${PROJECT_ID}/global/backendServices/frontend-backend
defaultCustomErrorResponsePolicy:
  errorResponseRules:
  - matchResponseCodes:
    - '503'
    - '500'
    - '502'
    - '504'
    path: /busy.html
    overrideResponseCode: 503
  errorService: https://www.googleapis.com/compute/v1/projects/${PROJECT_ID}/global/backendBuckets/busy-bucket
hostRules:
- hosts:
  - '*'
  pathMatcher: main
pathMatchers:
- name: main
  defaultService: https://www.googleapis.com/compute/v1/projects/${PROJECT_ID}/global/backendServices/frontend-backend
  pathRules:
  - paths:
    - /api/*
    service: https://www.googleapis.com/compute/v1/projects/${PROJECT_ID}/global/backendServices/backend-api
    customErrorResponsePolicy:
      errorResponseRules:
      - matchResponseCodes:
        - '503'
        - '500'
        - '502'
        - '504'
        path: /busy.html
        overrideResponseCode: 503
      errorService: https://www.googleapis.com/compute/v1/projects/${PROJECT_ID}/global/backendBuckets/busy-bucket
EOF

# 3. Import URL map với custom error response
echo "📤 Importing updated URL map with custom error response..."
gcloud compute url-maps import demo-lb \
  --source=/tmp/urlmap-with-error.yaml \
  --global \
  --project=$PROJECT_ID

echo "✅ URL map updated successfully!"

# 4. Verify configuration
echo "🔍 Verifying custom error response configuration..."
gcloud compute url-maps describe demo-lb \
  --global \
  --project=$PROJECT_ID \
  --format=yaml | grep -A 15 "customErrorResponsePolicy"

# Get LB IP
LB_IP=$(gcloud compute addresses describe lb-demo-ip \
  --global \
  --project=$PROJECT_ID \
  --format="value(address)")

echo ""
echo "==================================="
echo "✅ Custom Error Response Setup Complete!"
echo "==================================="
echo ""
echo "🌐 Load Balancer IP: $LB_IP"
echo ""
echo "📍 Test URLs:"
echo "   Frontend:        http://$LB_IP"
echo "   Normal API:      http://$LB_IP/api/data"
echo "   Error 503:       http://$LB_IP/api/error503"
echo "   Busy Page:       http://$LB_IP/busy.html"
echo ""
echo "⏰ Đợi 3-5 phút để Load Balancer update config"
echo ""
echo "🧪 Test commands:"
echo "   # Test error endpoint - sẽ thấy busy.html thay vì JSON"
echo "   curl http://$LB_IP/api/error503"
echo ""
echo "   # Mở browser để thấy trang đẹp"
echo "   open http://$LB_IP/api/error503"
echo ""
echo "   # Kiểm tra response headers"
echo "   curl -I http://$LB_IP/api/error503"
echo ""
echo "   # Load test để trigger real overload"
echo "   for i in {1..30}; do curl -s http://$LB_IP/api/slow?delay=5000 & done"
echo "==================================="
