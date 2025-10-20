#!/usr/bin/env bash
set -euo pipefail

export COMPOSE_HTTP_TIMEOUT=200
HOST_IP="${HOST_IP:-127.0.0.1}"   # можно переопределить в .env

red()   { printf "\033[31m%s\033[0m\n" "$*"; }
green() { printf "\033[32m%s\033[0m\n" "$*"; }
yellow(){ printf "\033[33m%s\033[0m\n" "$*"; }

die() { red "[x] $*"; exit 1; }

need_cmd() { command -v "$1" >/dev/null 2>&1 || die "Требуется утилита '$1'"; }

wait_health() {
  local name="$1" timeout="${2:-120}" waited=0
  # если у контейнера нет healthcheck — просто проверим, что он Running
  if ! docker inspect "$name" --format '{{json .State.Health}}' | grep -q . ; then
    yellow "[!] $name без healthcheck — проверяю, что контейнер запущен…"
    docker inspect "$name" --format '{{.State.Running}}' | grep -q true || die "$name не запущен"
    return 0
  fi
  yellow "[…] Жду HEALTH=healthy для $name (таймаут ${timeout}s)…"
  while true; do
    local st
    st="$(docker inspect "$name" --format '{{.State.Health.Status}}' || true)"
    case "$st" in
      healthy) green "[ok] $name: healthy"; return 0 ;;
      unhealthy) docker logs --tail 100 "$name" || true; die "$name: unhealthy" ;;
      starting) : ;;
      *) yellow "[?] $name: статус '$st'";;
    esac
    sleep 2
    waited=$((waited+2))
    [ "$waited" -ge "$timeout" ] && { docker logs --tail 100 "$name" || true; die "$name: истёк таймаут ожидания health"; }
  done
}

wait_http() {
  local url="$1" name="$2" timeout="${3:-60}" waited=0
  yellow "[…] Проверяю HTTP готовность $name: $url"
  while true; do
    if curl -fsS "$url" >/dev/null 2>&1; then
      green "[ok] $name готов"
      return 0
    fi
    sleep 2
    waited=$((waited+2))
    [ "$waited" -ge "$timeout" ] && die "$name не отвечает по $url"
  done
}

show_urls() {
  echo
  green "[✓] Стек поднят. URL сервисов:"
  echo "Grafana:     http://${HOST_IP}:3000"
  echo "Prometheus:  http://${HOST_IP}:9090"
  echo "RabbitMQ UI: http://${HOST_IP}:15672"
  echo "InfluxDB:    http://${HOST_IP}:8086"
  echo "Portainer:   http://${HOST_IP}:9000"
}

main() {
  need_cmd docker
  # поддержим и docker compose, и docker-compose (на всякий случай)
  if docker compose version >/dev/null 2>&1; then
    COMPOSE="docker compose"
  elif command -v docker-compose >/dev/null 2>&1; then
    COMPOSE="docker-compose"
  else
    die "Не найден Docker Compose (ни 'docker compose', ни 'docker-compose')"
  fi

  yellow "[i] Поднимаю стек…"
  $COMPOSE up -d

  # Проверки по контейнерам
  wait_health rabbitmq 120
  # Метрики RabbitMQ должны открываться без авторизации
  wait_http "http://${HOST_IP}:15692/metrics" "rabbitmq-metrics" 60
  # UI RabbitMQ хотя бы на TCP/HTTP HEAD
  curl -fsSI "http://${HOST_IP}:15672" >/dev/null 2>&1 || yellow "[!] RabbitMQ UI пока не ответил HTTP HEAD — это не критично, если контейнер healthy"

  # Prometheus ready
  wait_http "http://${HOST_IP}:9090/-/ready" "prometheus" 90

  # Node exporter наружу не публикуем — просто проверим, что контейнер жив
  docker inspect node-exporter --format '{{.State.Running}}' | grep -q true || die "node-exporter не запущен"
  green "[ok] node-exporter запущен"

  # Grafana health
  wait_http "http://${HOST_IP}:3000/api/health" "grafana" 120

  # InfluxDB health
  wait_http "http://${HOST_IP}:8086/health" "influxdb" 120

  # Telegraf: просто проверка Running + краткий хвост логов
  docker inspect telegraf --format '{{.State.Running}}' | grep -q true || die "telegraf не запущен"
  green "[ok] telegraf запущен"
  docker logs --since=30s telegraf >/dev/null 2>&1 || true

  # Portainer UI
  wait_http "http://${HOST_IP}:9000/api/status" "portainer" 90

  show_urls
}

main "$@"