#!/usr/bin/env bash
# 在局域网提供一个 APK 下载页（默认 8080 端口）。
# 用法: ./scripts/serve-apk.sh start|stop|restart|status
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
PID_FILE="$ROOT/.apk_server.pid"
LOG_FILE="$ROOT/apk_server.log"
PORT="${APK_PORT:-8080}"

lan_ip() {
  ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "127.0.0.1"
}

is_running() {
  [ -f "$PID_FILE" ] || return 1
  local pid
  pid="$(cat "$PID_FILE" 2>/dev/null)"
  [ -n "$pid" ] || return 1
  kill -0 "$pid" 2>/dev/null
}

write_index() {
  mkdir -p "$DIST"
  python3 - "$DIST" <<'PY'
import os, sys, html, time
root = sys.argv[1]
files = []
for name in sorted(os.listdir(root)):
    if name.lower().endswith(".apk"):
        p = os.path.join(root, name)
        size = os.path.getsize(p)
        mtime = time.strftime("%Y-%m-%d %H:%M", time.localtime(os.path.getmtime(p)))
        files.append((name, size, mtime))
rows = "\n".join(
    f'<li><a href="{html.escape(n)}">{html.escape(n)}</a>'
    f'<span>{s/1024/1024:.1f} MB · {m}</span></li>'
    for n, s, m in files
)
page = f"""<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>BabyGo 安装包</title>
<style>
:root{{color-scheme:light dark}}
body{{font:16px/1.6 -apple-system,"PingFang SC",sans-serif;margin:0;padding:32px 20px;background:#f6f7f9;color:#111}}
@media(prefers-color-scheme:dark){{body{{background:#15171a;color:#eaecef}}h1{{color:#fff}}li{{background:#1e2126;border-color:#2b3038}}li a{{color:#7fb3ff}}span{{color:#9aa3ad}}}}
main{{max-width:640px;margin:0 auto}}
h1{{font-size:20px;margin:0 0 6px}}
p.hint{{color:#777;margin:0 0 22px;font-size:14px}}
ul{{list-style:none;padding:0;margin:0}}
li{{display:flex;justify-content:space-between;align-items:center;gap:12px;
padding:14px 16px;margin-bottom:10px;background:#fff;border:1px solid #e6e8eb;border-radius:10px}}
li a{{text-decoration:none;font-weight:600;word-break:break-all}}
span{{font-size:13px;white-space:nowrap;opacity:.75}}
</style></head>
<body><main>
<h1>BabyGo 安装包</h1>
<p class="hint">手机与电脑需在同一 Wi-Fi。下载后允许「安装未知来源应用」。</p>
<ul>{rows or '<li>暂无 APK</li>'}</ul>
</main></body></html>"""
open(os.path.join(root, "index.html"), "w", encoding="utf-8").write(page)
PY
}

start() {
  if is_running; then
    echo "已在运行 (pid $(cat "$PID_FILE"))"
  else
    write_index
    cd "$DIST" || exit 1
    nohup python3 -m http.server "$PORT" --bind 0.0.0.0 >"$LOG_FILE" 2>&1 &
    echo $! >"$PID_FILE"
    sleep 1
    if is_running; then
      echo "下载服务已启动 (pid $(cat "$PID_FILE"))"
    else
      echo "启动失败，见 $LOG_FILE"; tail -10 "$LOG_FILE"; exit 1
    fi
  fi
  echo "页面: http://$(lan_ip):$PORT/"
  for f in "$DIST"/*.apk; do
    [ -e "$f" ] || continue
    echo "直链: http://$(lan_ip):$PORT/$(basename "$f")"
  done
}

stop() {
  if is_running; then
    kill "$(cat "$PID_FILE")" 2>/dev/null
    rm -f "$PID_FILE"
    echo "已停止"
  else
    rm -f "$PID_FILE"
    echo "未在运行"
  fi
}

status() {
  if is_running; then
    echo "运行中 (pid $(cat "$PID_FILE"))  端口 $PORT"
    echo "页面: http://$(lan_ip):$PORT/"
  else
    echo "未运行"
  fi
}

case "${1:-start}" in
  start) start ;;
  stop) stop ;;
  restart) stop; start ;;
  status) status ;;
  *) echo "用法: $0 start|stop|restart|status"; exit 1 ;;
esac
