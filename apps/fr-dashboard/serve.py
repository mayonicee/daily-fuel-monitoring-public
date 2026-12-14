#!/usr/bin/env python3
"""
serve.py — menyajikan index.html + fuel.html, mem-proxy panggilan ke Metabase (/mb/), dan
meneruskan /api/sheet ke deploy Vercel (SHEET_API_URL) karena function Vercel tidak jalan di sini.

Kenapa perlu: Metabase (OSS) tidak mengirim header CORS, jadi dashboard HTML yang dibuka
langsung dari file:// tidak bisa memanggil Metabase dari JavaScript. Skrip ini menyajikan
HTML di http://localhost:8765 dan meneruskan path /mb/api/... ke {METABASE_URL}/api/...
di origin yang sama, sehingga browser tidak memblokirnya.

Cara pakai (Python 3.8+, tanpa dependensi tambahan):
    python serve.py                      # buka http://localhost:8765
    set MB_API_KEY=mb_xxx && python serve.py     (Windows, opsional — lihat di bawah)
    MB_API_KEY=mb_xxx python serve.py            (macOS/Linux)

Autentikasi ke Metabase — pilih salah satu:
  1. API key (disarankan): admin Metabase membuat API key (Admin settings → Authentication →
     API keys) untuk grup yang boleh melihat collection Question #40–#48. Isi di env
     MB_API_KEY atau langsung di variabel API_KEY di bawah. Dengan ini uuid public link di
     HTML tidak perlu diisi.
  2. Public link: admin mengaktifkan Share → Public link di tiap Question, uuid-nya diisi
     ke MB_CARDS di fuel.html. Proxy tidak butuh API key.

Untuk hosting di server internal (bukan laptop), pakai reverse proxy IT — contoh nginx:

    server {
        listen 80;
        server_name fuel-dashboard.internal;
        root /var/www/fuel-dashboard;          # berisi index.html, fuel.html, assets/ (api/sheet.js butuh Vercel/Node)
        location /mb/ {
            proxy_pass https://metabase.beraucoal.co.id/;
            proxy_set_header Host metabase.beraucoal.co.id;
            proxy_ssl_server_name on;
            # proxy_set_header X-Api-Key "mb_xxx";   # kalau pakai API key
            proxy_read_timeout 120s;
        }
    }
"""
import http.server
import os
import socketserver
import sys
import urllib.error
import urllib.request

METABASE_URL = os.environ.get("METABASE_URL", "https://metabase.beraucoal.co.id").rstrip("/")
PORT = int(os.environ.get("PORT", "8765"))
PROXY_PREFIX = "/mb/"                               # harus sama dengan MB_PROXY_PATH di HTML
HERE = os.path.dirname(os.path.abspath(__file__))
INDEX = "index.html"  # Monthly / Daily / Per Unit (fuel.html di-embed)
KEY_FILE = os.path.join(HERE, "mb_api_key.txt")     # opsional — lihat catatan di bawah
# Data Monthly/Daily: api/sheet.js hanya berjalan di Vercel, jadi lokal diteruskan ke deploy produksi.
SHEET_API_URL = os.environ.get("SHEET_API_URL", "https://fuel-monitoring-ten.vercel.app/api/sheet")


def _load_api_key():
    """MB_API_KEY dari env var kalau ada; kalau tidak, coba baca mb_api_key.txt di folder
    ini (isinya cuma API key, tanpa kutip/baris lain) — supaya tidak perlu set env var
    ulang tiap buka terminal baru saat run.bat dipakai. File ini sudah di .gitignore,
    jadi key tidak pernah ikut ter-commit."""
    env_key = os.environ.get("MB_API_KEY", "")
    if env_key:
        return env_key
    if os.path.exists(KEY_FILE):
        try:
            with open(KEY_FILE, "r", encoding="utf-8") as f:
                return f.read().strip()
        except OSError:
            pass
    return ""


API_KEY = _load_api_key()          # atau isi langsung: API_KEY = "mb_xxx"

# Hanya endpoint ini yang boleh diteruskan — bukan proxy terbuka ke seluruh API Metabase.
ALLOWED_PREFIXES = ("/api/public/card/", "/api/card/")
ALLOWED_SUFFIX = "/query/json"


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=HERE, **kwargs)

    # ---- static ----
    def do_GET(self):
        if self.path in ("/", ""):
            self.path = "/" + INDEX
        if self.path.startswith(PROXY_PREFIX):
            return self._proxy("GET")
        if self.path.split("?", 1)[0] == "/api/sheet":
            return self._sheet()
        return super().do_GET()

    def _sheet(self):
        query = self.path.split("?", 1)[1] if "?" in self.path else ""
        url = SHEET_API_URL + ("?" + query if query else "")
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"Accept": "application/json"}), timeout=60) as resp:
                self._send(resp.status, resp.read(), resp.headers.get("Content-Type", "application/json"))
        except urllib.error.HTTPError as e:
            self._send(e.code, e.read(), e.headers.get("Content-Type", "application/json"))
        except Exception as e:  # jaringan / DNS
            msg = ('{"ok":false,"error":"gagal menghubungi %s: %s"}' % (SHEET_API_URL, str(e).replace('"', "'"))).encode()
            self._send(502, msg)

    def do_POST(self):
        if self.path.startswith(PROXY_PREFIX):
            return self._proxy("POST")
        self.send_error(404)

    def end_headers(self):
        # Data selalu segar — jangan cache HTML/JSON di browser
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    # ---- proxy ----
    def _proxy(self, method):
        target_path = "/" + self.path[len(PROXY_PREFIX):]
        path_only = target_path.split("?", 1)[0]
        if not (path_only.startswith(ALLOWED_PREFIXES) and path_only.endswith(ALLOWED_SUFFIX)):
            self._send(403, b'{"error":"endpoint tidak diizinkan lewat proxy ini"}')
            return
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else None
        req = urllib.request.Request(METABASE_URL + target_path, data=body, method=method)
        ctype = self.headers.get("Content-Type")
        if ctype:
            req.add_header("Content-Type", ctype)
        req.add_header("Accept", "application/json")
        if API_KEY:
            req.add_header("X-Api-Key", API_KEY)
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                data = resp.read()
                self._send(resp.status, data, resp.headers.get("Content-Type", "application/json"))
        except urllib.error.HTTPError as e:
            data = e.read()
            self._send(e.code, data, e.headers.get("Content-Type", "application/json"))
        except Exception as e:  # jaringan / DNS / VPN
            msg = ('{"error":"proxy gagal menghubungi Metabase: %s"}' % str(e).replace('"', "'")).encode()
            self._send(502, msg)

    def _send(self, status, data, ctype="application/json"):
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, fmt, *args):
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))


class ThreadedServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


if __name__ == "__main__":
    if not os.path.exists(os.path.join(HERE, INDEX)):
        print("!! %s tidak ditemukan di folder yang sama dengan serve.py" % INDEX)
        sys.exit(1)
    print("Fuel dashboard  : http://localhost:%d" % PORT)
    print("Proxy ke        : %s   (API key: %s)" % (METABASE_URL, "terpasang" if API_KEY else "tidak ada -> butuh public link uuid di HTML"))
    print("Tekan Ctrl+C untuk berhenti.")
    with ThreadedServer(("127.0.0.1", PORT), Handler) as httpd:
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            pass
