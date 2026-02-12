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

# 3. Tạo Busy Page Bucket
echo "📦 Creating busy page bucket..."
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

# Public access
gcloud storage buckets add-iam-policy-binding gs://${BUCKET_NAME} \
  --member=allUsers \
  --role=roles/storage.objectViewer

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

# Backend Bucket
gcloud compute backend-buckets create busy-bucket \
  --gcs-bucket-name=${BUCKET_NAME} \
  --enable-cdn \
  2>/dev/null || echo "Backend bucket exists"

# URL Map
gcloud compute url-maps create demo-lb \
  --default-service=frontend-backend \
  2>/dev/null || echo "URL map exists"

# Add path matchers
gcloud compute url-maps add-path-matcher demo-lb \
  --path-matcher-name=main \
  --default-service=frontend-backend \
  --new-hosts='*' \
  --path-rules="/api/*=backend-api" \
  2>/dev/null || echo "Path matcher already added"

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

# Lấy IP
LB_IP=$(gcloud compute addresses describe lb-demo-ip --global --format="value(address)")

echo ""
echo "==================================="
echo "✅ Deployment completed!"
echo "==================================="
echo "Load Balancer IP: $LB_IP"
echo ""
echo "Truy cập: http://$LB_IP"
echo ""
echo "Note: Có thể mất 5-10 phút để Load Balancer hoàn toàn active"
echo "==================================="
