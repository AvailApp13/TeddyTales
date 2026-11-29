#!/bin/bash
# Сервер готовой веб-сборки TeddyTales для стенда (порт 8151). Повторный запуск безвреден.
ROOT=/tmp/claude-0/-home-user-TeddyTales/80e45046-6c08-58de-a596-b9d2149c09f8/scratchpad/tabsrv
PORT=${1:-8151}
if python3 - "$PORT" <<'PY'
import socket, sys
s = socket.socket(); r = s.connect_ex(('127.0.0.1', int(sys.argv[1]))); s.close(); sys.exit(0 if r == 0 else 1)
PY
then echo "уже работает: http://127.0.0.1:$PORT/TeddyTales/"; exit 0; fi
cd "$ROOT" && nohup python3 -m http.server "$PORT" --bind 127.0.0.1 > /tmp/claude-0/-home-user-TeddyTales/80e45046-6c08-58de-a596-b9d2149c09f8/scratchpad/storyboard/stand/server_$PORT.log 2>&1 &
sleep 1; echo "запущен: http://127.0.0.1:$PORT/TeddyTales/"
