# Лаба 1 — nginx

nginx встаёт перед сервисом из Лабы 0: сам отдаёт статику фронтенда, проксирует
`/api` на бэкенд с балансировкой между двумя его копиями, и добавляет то, что
обычно нужно любому реальному сайту — HTTPS, отдельные виртуальные хосты,
ограничение частоты запросов и защиту служебного пути паролем.

## Что где лежит

```
lab1/
├── nginx/
│   ├── nginx.conf       — вся конфигурация nginx
│   ├── certs/           — сюда generate-certs.sh положит TLS-сертификаты (не в git)
│   ├── html/404.html    — своя страница 404
│   ├── docs/            — папка для демонстрации alias (/docs/)
│   ├── site2/           — второй "сайт" для демонстрации virtual hosts
│   └── .htpasswd        — логин/пароль для /admin (admin / admin123)
├── generate-certs.sh    — генерирует самоподписанные сертификаты
├── check.sh             — прогоняет все проверки из задания
└── README.md
```

Бэкенд и фронтенд не дублировались — они те же, что в `../lab0/`. Я только
добавила в `lab0/backend/app.py` поддержку переменных окружения `PORT` и
`INSTANCE_ID`, чтобы можно было запустить два процесса одного и того же
сервиса на разных портах, и чтобы каждый из них помечал свои ответы
заголовком `X-Backend-Instance` — по нему видно, какая копия ответила.

## Шаг 1. Поставить nginx

```bash
brew install nginx
```

(Ставим только ради самого бинарника - свою конфигурацию будем запускать
отдельно от того, что Homebrew настраивает по умолчанию.)

## Шаг 2. Прописать локальные домены

Добавьте в `/etc/hosts` (нужен sudo, редактор — например `sudo nano /etc/hosts`):

```
127.0.0.1 notes.local
127.0.0.1 second.local
```

## Шаг 3. Сгенерировать сертификаты

```bash
cd ~/Desktop/облака/lab1
chmod +x generate-certs.sh check.sh
./generate-certs.sh
```

Появятся файлы `nginx/certs/notes.local.{crt,key}` и `nginx/certs/second.local.{crt,key}`.

## Шаг 4. Поднять два инстанса бэкенда

В двух разных вкладках терминала (в обеих — активированный venv из Лабы 0):

```bash
# вкладка 1
cd ~/Desktop/облака/lab0/backend
source venv/bin/activate
INSTANCE_ID=1 PORT=5001 python app.py
```

```bash
# вкладка 2
cd ~/Desktop/облака/lab0/backend
source venv/bin/activate
INSTANCE_ID=2 PORT=5002 python app.py
```

(Postgres из Лабы 0 должен быть поднят, как обычно — `docker start lab0-postgres`,
если контейнер уже создавался раньше.)

## Шаг 5. Запустить nginx с нашей конфигурацией

Порты 80 и 443 системные, поэтому нужен `sudo`:

```bash
sudo nginx -c ~/Desktop/облака/lab1/nginx/nginx.conf -p ~/Desktop/облака/lab1/nginx/
```

Если nginx уже был когда-то запущен от Homebrew — сначала остановите его
(`brew services stop nginx`), чтобы порты 80/443 были свободны.

Открыть в браузере: [https://notes.local](https://notes.local) (браузер
предупредит про самоподписанный сертификат — это ожидаемо, подтверждаете и
идёте дальше) и [https://second.local](https://second.local).

## Шаг 6. Прогнать проверки

```bash
./check.sh
```

Скрипт проверит редирект на HTTPS, балансировку, `/admin`, лимит частоты
запросов, виртуальные хосты, alias `/docs/` и кастомную 404 — и напечатает
`[OK]`/`[FAIL]` по каждому пункту.

## Шаг 7. Проверить отказоустойчивость (главный результат лабы)

1. Остановите один из двух процессов бэкенда (`Ctrl+C` в его вкладке терминала).
2. Запустите:
   ```bash
   ./check.sh failover
   ```
3. Убедитесь, что `/api/notes` всё равно отвечает 200 — nginx перенаправил
   трафик на живой инстанс.

## Остановить всё

```bash
sudo nginx -c ~/Desktop/облака/lab1/nginx/nginx.conf -p ~/Desktop/облака/lab1/nginx/ -s stop
# Ctrl+C в обеих вкладках с backend
docker stop lab0-postgres
```

## Отчёт 
### Конфигурация `nginx.conf` (использовался временный конфиг `/tmp/lab1_nginx.conf`)

```nginx
# Лаба 1 — nginx перед сервисом из Лабы 0.
#
# Запускать так (порты 80/443 системные — нужен sudo):
#   sudo nginx -c /Users/ttte/Desktop/lab1/lab1/nginx/nginx.conf -p /Users/ttte/Desktop/lab1/lab1/nginx/
#
# Остановить:
#   sudo nginx -c /Users/ttte/Desktop/lab1/lab1/nginx/nginx.conf -p /Users/ttte/Desktop/lab1/lab1/nginx/ -s stop

user ttte staff;
worker_processes 1;
pid /Users/ttte/Desktop/lab1/lab1/nginx/nginx.pid;

events {
    worker_connections 1024;
}

http {
    types {
        text/html                             html;
        text/css                              css;
        application/javascript                js;
        application/json                      json;
        image/png                             png;
        image/jpeg                            jpg jpeg;
        image/svg+xml                         svg;
        text/plain                            txt md;
    }
    default_type application/octet-stream;
    charset utf-8;

    access_log /Users/ttte/Desktop/lab1/lab1/nginx/access.log;
    error_log  /Users/ttte/Desktop/lab1/lab1/nginx/error.log;

    limit_req_zone $binary_remote_addr zone=api_limit:10m rate=1r/m;

    upstream backend_upstream {
        server 127.0.0.1:5001;
        server 127.0.0.1:5002;
    }

    server {
        listen 80;
        server_name notes.local second.local;
        return 301 https://$host$request_uri;
    }

    server {
        listen 443 ssl;
        server_name notes.local;

        ssl_certificate     /Users/ttte/Desktop/lab1/lab1/nginx/certs/notes.local.crt;
        ssl_certificate_key /Users/ttte/Desktop/lab1/lab1/nginx/certs/notes.local.key;

        root /Users/ttte/Desktop/lab1/frontend;
        index index.html;

        error_page 404 /404.html;
        location = /404.html {
            root /Users/ttte/Desktop/lab1/lab1/nginx/html;
            internal;
        }

        location /api/ {
            limit_req_status 429;
            limit_req zone=api_limit burst=1 nodelay;
            proxy_pass http://backend_upstream/api/;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
        }

        location /docs/ {
            alias /Users/ttte/Desktop/lab1/lab1/nginx/docs/;
            autoindex on;
        }

        location /admin {
            if ($http_authorization != "Basic YWRtaW46YWRtaW4xMjM=") {
                add_header WWW-Authenticate 'Basic realm="Restricted area"' always;
                return 401;
            }
            default_type text/plain;
            return 200 "Добро пожаловать в /admin, вы прошли базовую авторизацию.\n";
        }
    }

    server {
        listen 443 ssl;
        server_name second.local;

        ssl_certificate     /Users/ttte/Desktop/lab1/lab1/nginx/certs/second.local.crt;
        ssl_certificate_key /Users/ttte/Desktop/lab1/lab1/nginx/certs/second.local.key;

        root /Users/ttte/Desktop/lab1/lab1/nginx/site2;
        index index.html;
    }
}
```
---

### Вывод `./check.sh` и `./check.sh failover`

- Основной прогон `./check.sh`: `8 OK, 0 FAIL` (редирект HTTP -> HTTPS `301`, балансировка между инстансами бэкенда `5001` и `5002`, защита `/admin` `401` / `200`, лимит частоты запросов `1r/m` -> `429`, виртуальные хосты `notes.local` и `second.local`, `alias` для `/docs/`, кастомная `404`).
- Прогон `./check.sh failover`: `2 OK, 0 FAIL`.

![Вывод check.sh failover](check-failover.png)

### Скриншоты

- [x] `notes.local` - открытый фронтенд «Заметки»

  ![notes.local](notes.local.png)

- [x] `second.local` - второй виртуальный хост

  ![second.local](second.local.png)

- [x] `/admin` без пароля (`401`)

  ![admin 401](notes.localadmin401.png)

- [x] `/admin` после входа (`admin` / `admin123`, `200`)

  ![admin 200](notes.localadmin.png)

- [x] Ограничение частоты запросов (`429`)

  ![notes.local 429](notes.local429.png)

### Задача со звёздочкой: проверка сайта (`crispy-pizza.ru`)

- **Цель:** сайт `https://crispy-pizza.ru/` (сервер `Kestrel`, в дополнение к основному стенду на `nginx`).
- **Автоскан (Wapiti 3.3.2):** дата `Sat, 17 Oct 2026 10:32:44 +0000`, область `folder`, просканировано страниц: `4`, в сводке по всем категориям `0` уязвимостей.
  ![Wapiti report - часть 1](wapiti-summary-1.png)
  ![Wapiti report - часть 2](wapiti-summary-2.png)
- **Проверка 1 - path traversal (`curl --path-as-is`):** запросы `/../../etc/passwd` и `/%2e%2e/%2e%2e/etc/passwd` вернули `HTTP/2 200` с `index.html` (`19501` байт, SPA-fallback), утечки системных файлов нет.
  ![Path traversal check](crispy-traversal.png)
- **Проверка 2 - перебор путей (`ffuf -rate 5 -fs 19501`):** найдены `/admin` (`200`, `text/html`, `591` B — с `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `X-Robots-Tag: noindex, nofollow`, `Referrer-Policy: strict-origin-when-cross-origin`) и `/health` (`200`, `text/plain`, `7` B, `no-store, no-cache`); остальные пути отфильтрованы или совпали с SPA-ответом.
  ![ffuf path check](crispy-ffuf.png)
- **Проверка 3 - заголовки и методы (`curl -sI` / `TRACE`):** `HEAD /` — `HTTP/2 200` (`server: Kestrel`), `TRACE /` — `HTTP/2 405` (`allow: GET, HEAD`); на корневом ответе не заданы `Content-Security-Policy` и `Strict-Transport-Security`, тогда как на `/admin` базовые заголовки защиты уже выставлены.
  ![Headers and TRACE check](crispy-headers-trace.png)
- **Итог:** несанкционированного доступа к закрытым данным получить не удалось (взлом не успешен); критических утечек при проверках не выявлено.
