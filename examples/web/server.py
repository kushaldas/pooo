"""Training-only static service; no upload, shell, or deliberate RCE endpoint."""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            body, status = b"ok\n", 200
        elif self.path == "/":
            try:
                body, status = Path("/srv/site/index.html").read_bytes(), 200
            except OSError:
                body, status = b"Content unavailable\n", 503
        else:
            body, status = b"Not found\n", 404
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
