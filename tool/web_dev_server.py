"""Uygulamayı geliştirmede tarayıcıda açar (Windows'ta iOS simülatörü yok, 4 Ara 2026).

Kullanım (Stelinda.Mobile klasöründen, API 5214'te açıkken):
    python -X utf8 tool/web_dev_server.py

- Uygulama: http://localhost:8091 (flutter run -d web-server, debug)
- Aracı:    http://localhost:8090
    /api/...        -> http://localhost:5214/api/...   (API'de CORS yok, tarayıcı için eklenir)
    /media?u=<adres> -> imzalı S3 adresi                (S3 tarayıcıya görsel baytı vermiyor)
    /__reload       -> hot reload
    /__restart      -> hot restart
Telefonda hiçbir şey değişmez: aracı yalnız web derlemesine dart-define ile verilir.

Ek argümanlar `flutter run`'a geçer. Hata ayıklama betiği (dwds client.js)
tarayıcıda çöküp uygulama açılmazsa (16 Ara 2026, "_JsonMap is not a subtype
of List") `--release` ile açılır; o zaman reload/restart çalışmaz:
    python -X utf8 tool/web_dev_server.py --release
"""

import json
import os
import shutil
import subprocess
import sys
import threading
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PROXY_PORT = 8090
APP_PORT = 8091
API = "http://localhost:5214"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOP = {"connection", "keep-alive", "transfer-encoding", "te", "trailer",
       "upgrade", "proxy-authorization", "proxy-authenticate", "host",
       "content-length", "accept-encoding"}

sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)


class Flutter:
    """`flutter run --machine` sürecini sürer: günlüğü yazar, reload/restart gönderir."""

    def __init__(self):
        exe = shutil.which("flutter") or "flutter"
        self.proc = subprocess.Popen(
            [exe, "run", "-d", "web-server", "--web-port", str(APP_PORT),
             "--web-hostname", "localhost", "--machine",
             f"--dart-define=API_BASE_URL=http://localhost:{PROXY_PORT}/api/",
             f"--dart-define=WEB_MEDIA_PROXY=http://localhost:{PROXY_PORT}/media?u=",
             *sys.argv[1:]],
            cwd=ROOT, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
        self.app_id = None
        self.next_id = 1
        self.pending = {}
        self.lock = threading.Lock()
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        for line in self.proc.stdout:
            line = line.rstrip()
            try:
                messages = json.loads(line) if line.startswith("[{") else None
            except ValueError:
                messages = None
            if not messages:
                print(line)
                continue
            for m in messages:
                if "id" in m and m["id"] in self.pending:
                    slot = self.pending[m["id"]]
                    slot["result"] = m
                    slot["done"].set()
                    continue
                event, params = m.get("event"), m.get("params", {})
                if event == "app.start":
                    self.app_id = params.get("appId")
                if event == "app.log":
                    print(params.get("log", ""))
                elif event == "app.progress" and params.get("message"):
                    print("[ilerleme]", params["message"])
                elif event in ("app.started", "app.stop", "app.webLaunchUrl", "daemon.logMessage"):
                    print(f"[{event}]", json.dumps(params, ensure_ascii=False))
        print("[flutter süreci bitti]", self.proc.wait())

    def restart(self, full):
        if not self.app_id:
            return {"error": "uygulama henüz başlamadı"}
        with self.lock:
            rid = self.next_id
            self.next_id += 1
            slot = {"done": threading.Event()}
            self.pending[rid] = slot
            self.proc.stdin.write(json.dumps([{
                "id": rid, "method": "app.restart",
                "params": {"appId": self.app_id, "fullRestart": full, "pause": False}}]) + "\n")
            self.proc.stdin.flush()
        slot["done"].wait(300)
        self.pending.pop(rid, None)
        return slot.get("result", {"error": "zaman aşımı"})


FLUTTER = None


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass

    def _cors(self):
        origin = self.headers.get("Origin", "")
        if origin.startswith("http://localhost:") or origin.startswith("http://127.0.0.1:"):
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Vary", "Origin")
            self.send_header("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
            self.send_header("Access-Control-Allow-Headers",
                             self.headers.get("Access-Control-Request-Headers", "*"))
            self.send_header("Access-Control-Max-Age", "600")

    def _send(self, status, body, headers=()):
        self.send_response(status)
        for k, v in headers:
            self.send_header(k, v)
        self._cors()
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self._send(204, b"")

    def _forward(self, url, method, body=None, headers=None):
        req = urllib.request.Request(url, data=body, method=method, headers=headers or {})
        try:
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.status, r.read(), r.getheaders()
        except urllib.error.HTTPError as e:
            return e.code, e.read(), e.headers.items()

    def _handle(self):
        path = self.path
        if path.startswith("/__reload") or path.startswith("/__restart"):
            result = FLUTTER.restart(full=path.startswith("/__restart"))
            self._send(200, json.dumps(result, ensure_ascii=False).encode(),
                       [("Content-Type", "application/json; charset=utf-8")])
            return
        if path.startswith("/media"):
            url = urllib.parse.parse_qs(urllib.parse.urlsplit(path).query).get("u", [""])[0]
            host = urllib.parse.urlsplit(url).hostname or ""
            if not url.startswith("https://") or not host.endswith(".amazonaws.com"):
                self._send(400, "yalnız S3 adresi".encode())
                return
            status, body, headers = self._forward(url, "GET")
            keep = [(k, v) for k, v in headers if k.lower() in ("content-type", "etag", "last-modified")]
            self._send(status, body, keep + [("Cache-Control", "max-age=3600")])
            return
        if path.startswith("/api/"):
            length = int(self.headers.get("Content-Length") or 0)
            body = self.rfile.read(length) if length else None
            fwd = {k: v for k, v in self.headers.items()
                   if k.lower() not in HOP and k.lower() != "origin" and not k.lower().startswith("sec-")}
            status, data, headers = self._forward(API + path, self.command, body, fwd)
            keep = [(k, v) for k, v in headers if k.lower() not in HOP
                    and not k.lower().startswith("access-control-")]
            self._send(status, data, keep)
            return
        self._send(404, b"")

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = _handle


if __name__ == "__main__":
    FLUTTER = Flutter()
    server = ThreadingHTTPServer(("localhost", PROXY_PORT), Handler)
    print(f"[aracı] http://localhost:{PROXY_PORT}  uygulama: http://localhost:{APP_PORT}")
    try:
        server.serve_forever()
    finally:
        FLUTTER.proc.terminate()
