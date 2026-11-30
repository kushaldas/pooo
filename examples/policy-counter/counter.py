"""A single-button lab. Redis owns the counter and increments it atomically."""
import secrets
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import urlencode

import redis
from redis.backoff import NoBackoff
from redis.retry import Retry

KEY = "ch20:clicks"
TOKEN = secrets.token_hex(32)
store = redis.Redis(
    host="ch20-db", username="counter",
    password=Path("/run/secrets/counter-password").read_text().strip(),
    socket_connect_timeout=2, socket_timeout=2, retry=Retry(NoBackoff(), 0),
)


class Counter(BaseHTTPRequestHandler):
    def send_body(self, status, body):
        self.send_response(status)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path != "/":
            self.send_error(404)
            return
        try:
            count = int(store.get(KEY) or 0)
        except (redis.RedisError, ValueError):
            self.send_error(503, "Counter unavailable")
            return
        self.send_body(200, f"""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>Redis counter</title>
<style>body{{max-width:28rem;margin:12vh auto;padding:1rem;background:#f6f5ef;color:#17352c;font:1.2rem system-ui}}
output{{display:block;font:bold 5rem monospace;margin:1rem 0}}button{{padding:.7em 1.3em;background:#174e3b;color:white;border:0;border-radius:.3em;font:inherit}}</style>
<h1>Redis counter</h1><output>{count}</output><form method="post" action="/increment">
<input type="hidden" name="token" value="{TOKEN}"><button>Increase by one</button></form></html>""".encode())

    def do_POST(self):
        if self.path != "/increment":
            self.send_error(404)
            return
        expected = urlencode({"token": TOKEN}).encode()
        if self.headers.get("Content-Type") != "application/x-www-form-urlencoded" or self.headers.get("Content-Length") != str(len(expected)):
            self.send_error(403)
            return
        if not secrets.compare_digest(self.rfile.read(len(expected)), expected):
            self.send_error(403)
            return
        try:
            store.execute_command("INCR", KEY)
        except redis.RedisError:
            self.send_error(503, "Counter unavailable")
            return
        self.send_response(303)
        self.send_header("Location", "/")
        self.end_headers()


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 8080), Counter).serve_forever()
