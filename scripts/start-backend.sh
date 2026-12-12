#!/bin/bash
# macOS 后端常驻启动脚本（nohup + pid 文件）。
# 用法：
#   ./scripts/start-backend.sh          # 启动
#   ./scripts/start-backend.sh stop     # 停止
#   ./scripts/start-backend.sh restart  # 重启
#   ./scripts/start-backend.sh status   # 查看状态
set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BACKEND="$ROOT/BabyGo-backend"
PID_FILE="$BACKEND/backend.pid"
LOG_FILE="$BACKEND/backend.log"
PYTHON="$BACKEND/venv/bin/python"
PORT=8000

is_running() {
  [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null
}

case "${1:-start}" in
  stop)
    if is_running; then
      kill "$(cat "$PID_FILE")" 2>/dev/null || true
      rm -f "$PID_FILE"
      echo "后端已停止"
    else
      echo "后端未在运行"
    fi
    ;;
  restart)
    "$0" stop
    sleep 1
    "$0" start
    ;;
  status)
    if is_running; then
      echo "后端运行中 (pid=$(cat "$PID_FILE"))"
      lsof -nP -iTCP:$PORT -sTCP:LISTEN 2>/dev/null | tail -n +1 || true
    else
      echo "后端未在运行"
    fi
    ;;
  start)
    if is_running; then
      echo "后端已在运行 (pid=$(cat "$PID_FILE"))"
      exit 0
    fi
    cd "$BACKEND"
    nohup "$PYTHON" -m uvicorn app.main:app --host 0.0.0.0 --port $PORT >> "$LOG_FILE" 2>&1 &
    echo $! > "$PID_FILE"
    # 等待健康检查通过
    for i in $(seq 1 20); do
      if curl -sf "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
        echo "后端已启动 (pid=$(cat "$PID_FILE"))，日志: $LOG_FILE"
        exit 0
      fi
      sleep 1
    done
    echo "启动超时，请查看日志: $LOG_FILE"
    tail -20 "$LOG_FILE"
    exit 1
    ;;
  *)
    echo "用法: $0 {start|stop|restart|status}"
    exit 1
    ;;
esac
