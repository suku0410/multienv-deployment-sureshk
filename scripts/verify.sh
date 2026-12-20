#!/usr/bin/env bash
# Deployment verification - run from the project root after
# `docker compose up -d --build`. Screenshot the output as evidence.
# Usage: ./scripts/verify.sh [HOST]     (default: localhost)

HOST="${1:-localhost}"
PASS=0; FAIL=0
green() { printf "\033[32m%s\033[0m\n" "$*"; }
red()   { printf "\033[31m%s\033[0m\n" "$*"; }
title() { printf "\n\033[1;34m==== %s ====\033[0m\n" "$*"; }
check() {  # check "<name>" <expected-code> <url>
  local code; code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "$3")
  if [ "$code" = "$2" ]; then green "PASS [$code] $1  ($3)"; PASS=$((PASS+1));
  else red "FAIL [$code] $1  ($3) - expected $2"; FAIL=$((FAIL+1)); fi
}

title "1. Running containers"
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

title "2. Containers on multienv-net"
docker network inspect multienv-net --format '{{range .Containers}}{{.Name}} -> {{.IPv4Address}}{{"\n"}}{{end}}'

title "3. Frontend URLs (port 3000)"
check "Frontend home"        200 "http://$HOST:3000/"
check "Development page"     200 "http://$HOST:3000/dev"
check "Production page"      200 "http://$HOST:3000/prod"

title "4. Backends directly"
check "Dev backend UI"       200 "http://$HOST:3001/"
check "Dev backend API"      200 "http://$HOST:3001/api/tickets"
check "Prod backend UI"      200 "http://$HOST:3002/"
check "Prod backend API"     200 "http://$HOST:3002/api/tickets"

title "5. Frontend -> backend (through nginx proxy)"
check "Dev API via frontend"  200 "http://$HOST:3000/api/dev/api/tickets"
check "Prod API via frontend" 200 "http://$HOST:3000/api/prod/api/tickets"
echo "DEV : $(curl -s http://$HOST:3000/api/dev/api/tickets | head -c 160)..."
echo "PROD: $(curl -s http://$HOST:3000/api/prod/api/tickets | head -c 160)..."

title "6. Container-to-container DNS"
for t in backend-dev:3001 backend-prod:3002; do
  if docker exec frontend wget -qO- "http://$t/api/tickets" >/dev/null 2>&1; then
    green "PASS frontend -> $t"; PASS=$((PASS+1)); else red "FAIL frontend -> $t"; FAIL=$((FAIL+1)); fi
done
if docker exec mongo mongosh --quiet --eval "db.adminCommand('ping').ok" | grep -q 1; then
  green "PASS mongo is answering"; PASS=$((PASS+1)); else red "FAIL mongo ping"; FAIL=$((FAIL+1)); fi

title "7. Environment variables"
docker exec backend-dev  sh -c 'echo "backend-dev : PORT=$PORT MONGO_URI=$MONGO_URI FLASK_DEBUG=$FLASK_DEBUG"'
docker exec backend-prod sh -c 'echo "backend-prod: PORT=$PORT MONGO_URI=$MONGO_URI FLASK_DEBUG=$FLASK_DEBUG"'
docker exec frontend     sh -c 'echo "frontend    : DEV_BACKEND_URL=$DEV_BACKEND_URL PROD_BACKEND_URL=$PROD_BACKEND_URL"'

title "Summary"
echo "Passed: $PASS   Failed: $FAIL"
[ "$FAIL" -eq 0 ] && green "ALL CHECKS PASSED" || red "SOME CHECKS FAILED - see Troubleshooting in README.md"
