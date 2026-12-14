#!/bin/bash
# Deploy the standalone PUBLIC screener-check service (dashboard/backend/screener_service.py)
# as its own Cloud Run service, separate from the dashboard API.
#
# Usage: ./scripts/deploy_screener_service.sh "https://landing.example.org[,https://other.origin]"
#
# Security posture (reviewed with the PI 2026-12-11):
#   * separate service => none of the dashboard's credentials exist in this environment
#   * the ONLY secret is the HMAC key, mounted from Secret Manager (applicant-review-ip-secret)
#   * --max-instances caps cost under abuse; the app also rate-limits per client IP
#   * --ingress=all + --allow-unauthenticated are REQUIRED here (applicants call it from anywhere);
#     that is exactly why it is not the dashboard API.
# First-time setup (once, by a project owner):
#   python3 -c 'import secrets; print(secrets.token_urlsafe(48))' | \
#     gcloud secrets create applicant-review-ip-secret --data-file=- --project=r01-redditx-suicide
#   The DASHBOARD API must get the same secret (APPLICANT_REVIEW_IP_SECRET) so it can verify
#   payloads at DET time: add it to the dashboard service with --update-secrets, never --set-env-vars.
set -euo pipefail

ORIGINS="${1:-}"
if [[ -z "$ORIGINS" ]]; then
  echo "Usage: $0 \"https://landing-page-origin[,https://second-origin]\""
  exit 1
fi
if [[ "$ORIGINS" == *"*"* ]]; then
  echo "Refusing: wildcard origins are not allowed."
  exit 1
fi

PROJECT=r01-redditx-suicide
REGION=us-central1
SERVICE=socialscope-screener-check
IMAGE="us-central1-docker.pkg.dev/${PROJECT}/cloud-run-source-deploy/${SERVICE}:$(date +%Y%m%d-%H%M%S)"
BACKEND_DIR="$(cd "$(dirname "$0")/../dashboard/backend" && pwd)"
cd "$BACKEND_DIR"

echo "== building $IMAGE"
gcloud builds submit --config cloudbuild.screener.yaml --substitutions="_IMAGE=${IMAGE}" --project="$PROJECT" .

echo "== deploying $SERVICE"
gcloud run deploy "$SERVICE" \
  --image="$IMAGE" \
  --region="$REGION" \
  --project="$PROJECT" \
  --platform=managed \
  --ingress=all \
  --allow-unauthenticated \
  --min-instances=0 \
  --max-instances=3 \
  --concurrency=80 \
  --cpu=1 \
  --memory=256Mi \
  --timeout=10 \
  --set-secrets="APPLICANT_REVIEW_IP_SECRET=applicant-review-ip-secret:latest" \
  --set-env-vars="APPLICANT_REVIEW_CORS_ORIGINS=${ORIGINS},SCREENER_RATE_LIMIT=30/minute"

URL=$(gcloud run services describe "$SERVICE" --region="$REGION" --project="$PROJECT" --format='value(status.url)')
echo ""
echo "Deployed: $URL"
echo "Post-deploy checks (run these and paste results in the PR / memory):"
echo "  curl -s -o /dev/null -w '%{http_code}\\n' $URL/api/screener/healthz                       # 200"
echo "  curl -s -o /dev/null -w '%{http_code}\\n' $URL/api/participants              # 404"
echo "  curl -s -o /dev/null -w '%{http_code}\\n' -X POST $URL/api/screener/ip-check # 405"
echo "  curl -s -H 'X-Forwarded-For: 8.8.8.8' $URL/api/screener/ip-check | python3 -c \"import sys,json,base64; p=json.load(sys.stdin)['payload'].split('.')[0]; print(base64.urlsafe_b64decode(p+'='*(-len(p)%4)))\"   # ip must be YOUR address, not 8.8.8.8"
echo "  curl -s -D - -o /dev/null -H 'Origin: https://evil.example' $URL/api/screener/ip-check | grep -i access-control   # no header"
echo "  for i in \$(seq 1 35); do curl -s -o /dev/null -w '%{http_code} ' $URL/api/screener/ip-check; done; echo   # 429s at the end"
