#!/usr/bin/env bash
# Usage: ./compose-control.sh [start|stop|clean]
#   start : docker compose up -d --build, wait for PostgreSQL (pg_isready), smoke-test /actuator/health
#   stop  : docker compose stop
#   clean : docker compose down -v
set -uo pipefail
cd "$(dirname "$0")"

GREEN='\033[1;32m'; RED='\033[1;31m'; YELLOW='\033[1;33m'; NC='\033[0m'
PG_TIMEOUT=10                                    # seconds, checked every 2s
HEALTH_TIMEOUT=${HEALTH_TIMEOUT:-60}             # seconds for the JVM to start answering HTTP
HEALTH_URL=${HEALTH_URL:-http://localhost:8080/actuator/health}

info() { echo -e "${YELLOW}>>> $*${NC}"; }

fail() {
  echo -e "${RED}[LỖI] $*${NC}"
  echo -e "${RED}----- 20 dòng log cuối của backend -----${NC}"
  docker compose logs --no-color --tail 20 backend
  echo -e "${RED}----- Dọn dẹp: docker compose down -----${NC}"
  docker compose down
  exit 1
}

load_env() {
  [ -f .env ] || { echo -e "${RED}[LỖI] Thiếu file .env (cp .env.example .env)${NC}"; exit 1; }
  set -a; . ./.env; set +a
}

start() {
  load_env
  info "docker compose up -d --build"
  docker compose up -d --build || fail "docker compose up thất bại"

  info "Chờ PostgreSQL sẵn sàng (pg_isready mỗi 2s, timeout ${PG_TIMEOUT}s)"
  local waited=0
  # -h 127.0.0.1: the temporary init server listens on the unix socket only, so TCP means really ready
  until docker compose exec -T postgres pg_isready -h 127.0.0.1 -U "$DB_USER" -d "$DB_NAME"; do
    waited=$((waited + 2))
    [ "$waited" -ge "$PG_TIMEOUT" ] && fail "PostgreSQL không sẵn sàng sau ${PG_TIMEOUT}s"
    sleep 2
  done

  info "Kiểm tra API ${HEALTH_URL}"
  local out code body
  waited=0
  while :; do
    out=$(curl -s -w '\n%{http_code}' "$HEALTH_URL")
    code=${out##*$'\n'}; body=${out%$'\n'*}
    [ "$code" != "000" ] && break                # backend answered (any HTTP status)
    waited=$((waited + 2))
    [ "$waited" -ge "$HEALTH_TIMEOUT" ] && fail "Backend không phản hồi sau ${HEALTH_TIMEOUT}s"
    sleep 2
  done
  echo "HTTP $code $body"

  if [ "$code" = "200" ] && grep -q '"status":"UP"' <<<"$body"; then
    echo -e "${GREEN}HỆ THỐNG QUICKBITE HOẠT ĐỘNG ỔN ĐỊNH!${NC}"
    exit 0
  fi
  fail "API /actuator/health báo lỗi (HTTP $code)"
}

case "${1:-}" in
  start) start ;;
  stop)  load_env; docker compose stop ;;
  clean) load_env; docker compose down -v ;;
  *) echo "Usage: $0 [start|stop|clean]" >&2; exit 2 ;;
esac
