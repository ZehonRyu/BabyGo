"""局域网服务器发现：UDP 广播应答，供 App 自动获取 API 地址。"""
import json
import socket
import threading

from app.core.config import settings

MAGIC = b"BABYGO_DISCOVER_V1"


def _lan_ip() -> str:
    """取本机在局域网里的 IP（UDP connect 不实际发包，无需外网可达）。"""
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("8.8.8.8", 80))
        return s.getsockname()[0]
    except Exception:
        return "127.0.0.1"
    finally:
        s.close()


def _serve() -> None:
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    sock.bind(("0.0.0.0", settings.DISCOVERY_PORT))
    payload = json.dumps({
        "api": f"http://{_lan_ip()}:{settings.DISCOVERY_API_PORT}/api",
        "name": "小成长星",
    }, ensure_ascii=False).encode("utf-8")
    while True:
        try:
            data, addr = sock.recvfrom(1024)
            if data.strip() == MAGIC:
                sock.sendto(payload, addr)
        except Exception:
            continue


_started = False


def start_lan_discovery() -> None:
    """幂等启动；失败不影响主服务。"""
    global _started
    if _started or not settings.DISCOVERY_ENABLED:
        return
    _started = True
    try:
        threading.Thread(target=_serve, daemon=True, name="lan-discovery").start()
    except Exception:
        pass
