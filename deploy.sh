#!/bin/bash
set -e

PROJECT_ID="terraform-gcp-450004"
REGION="asia-southeast1"
BUCKET_NAME="${PROJECT_ID}-busy-page"

echo "==================================="
echo "Starting deployment..."
echo "==================================="

# 1. Deploy Backend
echo "📦 Deploying backend..."
gcloud run deploy backend-service \
  --source ./backend \
  --region $REGION \
  --project $PROJECT_ID \
  --platform managed \
  --allow-unauthenticated \
  --min-instances 1 \
  --max-instances 2 \
  --memory 512Mi \
  --cpu 1

# 2. Deploy Frontend
echo "📦 Deploying frontend..."
gcloud run deploy frontend-service \
  --source ./frontend \
  --region $REGION \
  --project $PROJECT_ID \
  --platform managed \
  --allow-unauthenticated \
  --min-instances 1 \
  --max-instances 2 \
  --memory 512Mi

# 3. Tạo Busy Page Bucket (PRIVATE - không có allUsers)
echo "📦 Creating private busy page bucket..."
gcloud storage buckets create gs://${BUCKET_NAME} \
  --project=$PROJECT_ID \
  --location=$REGION \
  --uniform-bucket-level-access \
  2>/dev/null || echo "Bucket already exists"

# Upload busy.html
cat > /tmp/busy.html << 'EOF'
<!DOCTYPE html>
<html>
<head>
    <title>Hệ thống đang bận</title>
    <meta charset="UTF-8">
    <style>
        body {
            font-family: Arial, sans-serif;
            text-align: center;
            padding: 50px;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
        }
        .container {
            background: rgba(255,255,255,0.1);
            padding: 40px;
            border-radius: 10px;
            max-width: 600px;
            margin: 0 auto;
        }
        h1 { font-size: 48px; margin: 20px 0; }
        p { font-size: 20px; }
        .refresh-btn {
            background: white;
            color: #667eea;
            border: none;
            padding: 15px 30px;
            font-size: 18px;
            border-radius: 5px;
            cursor: pointer;
            margin-top: 20px;
        }
    </style>
</head>
<body>
    <div class="container">
        <h1>⏳ Hệ thống đang quá tải</h1>
        <p>Chúng tôi đang xử lý nhiều yêu cầu. Vui lòng thử lại sau vài phút.</p>
        <button class="refresh-btn" onclick="location.reload()">Thử lại</button>
    </div>
    <script>
        setTimeout(() => window.location.href = '/', 30000);
    </script>
</body>
</html>
EOF

gcloud storage cp /tmp/busy.html gs://${BUCKET_NAME}/

# 4. Lấy Project Number để tạo CDN service account
echo "🔑 Configuring private bucket access for Cloud CDN..."
PROJECT_NUMBER=$(gcloud projects describe $PROJECT_ID --format="value(projectNumber)")

# 4. Tạo Load Balancer
echo "🔧 Setting up Load Balancer..."

# Reserve IP
gcloud compute addresses create lb-demo-ip \
  --ip-version=IPV4 \
  --global \
  2>/dev/null || echo "IP already exists"

# NEG cho Frontend
gcloud compute network-endpoint-groups create frontend-neg \
  --region=$REGION \
  --network-endpoint-type=serverless \
  --cloud-run-service=frontend-service \
  2>/dev/null || echo "Frontend NEG exists"

# NEG cho Backend
gcloud compute network-endpoint-groups create backend-neg \
  --region=$REGION \
  --network-endpoint-type=serverless \
  --cloud-run-service=backend-service \
  2>/dev/null || echo "Backend NEG exists"

# Backend Service cho Frontend
gcloud compute backend-services create frontend-backend \
  --global \
  --load-balancing-scheme=EXTERNAL_MANAGED \
  2>/dev/null || echo "Frontend backend exists"

gcloud compute backend-services add-backend frontend-backend \
  --global \
  --network-endpoint-group=frontend-neg \
  --network-endpoint-group-region=$REGION \
  2>/dev/null || echo "Frontend backend already added"

# Backend Service cho API
gcloud compute backend-services create backend-api \
  --global \
  --load-balancing-scheme=EXTERNAL_MANAGED \
  2>/dev/null || echo "Backend API exists"

gcloud compute backend-services add-backend backend-api \
  --global \
  --network-endpoint-group=backend-neg \
  --network-endpoint-group-region=$REGION \
  2>/dev/null || echo "Backend API already added"

# Backend Bucket với CDN enabled
gcloud compute backend-buckets create busy-bucket \
  --gcs-bucket-name=${BUCKET_NAME} \
  --enable-cdn \
  2>/dev/null || echo "Backend bucket exists"

# ✅ Cấp quyền CHỈ cho Cloud CDN service account (không phải allUsers)
# Service account này được tạo tự động khi backend-bucket có CDN enabled
# Phải chạy sau khi tạo backend-bucket để service account tồn tại
echo "🔐 Granting CDN cache fill service account access to private bucket..."
gcloud storage buckets add-iam-policy-binding gs://${BUCKET_NAME} \
  --member="serviceAccount:service-${PROJECT_NUMBER}@cloud-cdn-fill.iam.gserviceaccount.com" \
  --role="roles/storage.objectViewer"

# 5. Tạo URL Map với Custom Error Response + CDN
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

gcloud compute url-maps import demo-lb \
  --source=/tmp/urlmap-with-error.yaml \
  --global \
  --project=$PROJECT_ID

echo "✅ URL map created with custom error response!"

# HTTP Proxy
gcloud compute target-http-proxies create demo-http-proxy \
  --url-map=demo-lb \
  2>/dev/null || echo "HTTP proxy exists"

# Forwarding Rule
gcloud compute forwarding-rules create demo-http-rule \
  --load-balancing-scheme=EXTERNAL_MANAGED \
  --network-tier=PREMIUM \
  --address=lb-demo-ip \
  --global \
  --target-http-proxy=demo-http-proxy \
  --ports=80 \
  2>/dev/null || echo "Forwarding rule exists"

# 6. Verify
echo "🔍 Verifying custom error response configuration..."
gcloud compute url-maps describe demo-lb \
  --global \
  --project=$PROJECT_ID \
  --format=yaml | grep -A 15 "customErrorResponsePolicy"

# Verify bucket vẫn private (không có allUsers)
echo "🔒 Verifying bucket is private..."
gcloud storage buckets get-iam-policy gs://${BUCKET_NAME} \
  --format=json | python3 -c "
import json, sys
policy = json.load(sys.stdin)
bindings = policy.get('bindings', [])
is_public = any(
  m in ['allUsers', 'allAuthenticatedUsers']
  for b in bindings for m in b.get('members', [])
)
print('❌ WARNING: Bucket is PUBLIC!' if is_public else '✅ Bucket is PRIVATE - only CDN can access')
"

LB_IP=$(gcloud compute addresses describe lb-demo-ip \
  --global \
  --project=$PROJECT_ID \
  --format="value(address)")

echo ""
echo "==================================="
echo "✅ Deployment completed!"
echo "==================================="
echo "🌐 Load Balancer IP: $LB_IP"
echo ""
echo "🔒 Security:"
echo "   Bucket gs://${BUCKET_NAME} là PRIVATE"
echo "   Chỉ service-${PROJECT_NUMBER}@cloud-cdn-fill.iam.gserviceaccount.com có quyền đọc"
echo "   User KHÔNG thể truy cập bucket trực tiếp"
echo ""
echo "📍 Test URLs:"
echo "   Frontend:        http://$LB_IP"
echo "   Normal API:      http://$LB_IP/api/data"
echo "   Error 503:       http://$LB_IP/api/error503"
echo ""
echo "⏰ Note: Mất 5-10 phút để Load Balancer hoàn toàn active"
echo ""
echo "🧪 Test commands:"
echo "   curl http://$LB_IP/api/error503"
echo "   curl -I http://$LB_IP/api/error503"
echo "   # Truy cập thẳng bucket sẽ bị 403:"
echo "   curl https://storage.googleapis.com/${BUCKET_NAME}/busy.html"
echo "==================================="
