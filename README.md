# RabbitMQ + Prometheus + InfluxDB + Grafana (IP-based, no TLS)

Переработанная конфигурация без Nginx/Certbot: доступ к сервисам напрямую по IP и портам.

## Сервисы и порты
- RabbitMQ AMQP: `5672`
- RabbitMQ Management UI: `15672`
- RabbitMQ Prometheus metrics: `15692`
- MQTT (RabbitMQ MQTT plugin): `1883`
- Web MQTT: `15675`
- Prometheus UI/API: `9090`
- Grafana UI: `3000`
- InfluxDB v2 UI/API: `8086`
- Node Exporter (внутри сети Docker, не публикуется наружу): `9100`

## Быстрый старт
```bash
cp .env-sample .env
docker compose up -d
```

Зайдите в Grafana: `http://<IP>:3000` (логин/пароль из `.env`).  
Prometheus: `http://<IP>:9090`  
RabbitMQ UI: `http://<IP>:15672` (создайте пользователя в UI, т.к. guest запрещён извне).  
InfluxDB: `http://<IP>:8086` (инициализация автоконфигом).

## Описание потоков метрик
- **Prometheus → Grafana:** собирает метрики с RabbitMQ (`:15692`) и `node-exporter`.  
- **Telegraf → InfluxDB → Grafana:** собирает системные/докерные метрики и пишет в InfluxDB v2.

Мы намеренно **не** собираем метрики RabbitMQ в Telegraf, чтобы избежать дублирования. Если нужно, добавьте input в `conf/telegraf/telegraf.conf`.

## Профили
Можно оставить все сервисы включенными. Если хотите отключить InfluxDB/Telegraf или Prometheus, закомментируйте соответствующие сервисы в `docker-compose.yml`.

## Безопасность
- Смените пароли/токены в `.env`.
- Закройте ненужные порты на уровне фаервола.
- Для продакшена добавьте резервные копии томов.
