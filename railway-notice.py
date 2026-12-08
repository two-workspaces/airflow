"""Serve one page that says what to fix, with HTTP 200 so the deploy doesn't crash-loop."""
import html, os, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import socket

msg = sys.argv[1] if len(sys.argv) > 1 else "Airflow is not configured."
page = f"""<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1">
<title>Apache Airflow needs attention</title>
<style>body{{font:16px/1.5 system-ui,sans-serif;max-width:40rem;margin:4rem auto;padding:0 1rem;color:#222}}
h1{{font-size:1.4rem}}p.m{{background:#fff4e5;border-left:4px solid #f08c00;padding:.8rem 1rem}}</style>
<h1>Apache Airflow is not running yet</h1><p class=m>{html.escape(msg)}</p>
<p>Fix it in the service's <b>Variables</b> or <b>Settings</b> tab on Railway and the service redeploys.
The deploy logs have the details.</p>""".encode()


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(page)))
        self.end_headers()
        self.wfile.write(page)

    do_HEAD = do_GET

    def log_message(self, *a):
        pass


class S(ThreadingHTTPServer):
    address_family = socket.AF_INET6

    def server_bind(self):
        self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
        super().server_bind()


S(("::", int(os.environ.get("PORT", "8080"))), H).serve_forever()
