#!/usr/bin/env python3
"""Suspends an actor on request, because k6 cannot run commands itself.

POST http://127.0.0.1:9900/suspend/<actor>
"""
import re
import subprocess
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        match = re.fullmatch(r"/suspend/(p\d+)", self.path)
        if not match:
            return self.reply(404)
        try:
            done = subprocess.run(
                ["kubectl-ate", "suspend", "actor", match[1], "-a", "ate-demo-parking"],
                capture_output=True, text=True, timeout=25)
        except subprocess.TimeoutExpired:
            print(f"suspend {match[1]}: timed out", flush=True)
            return self.reply(500)
        if done.returncode != 0:
            print(f"suspend {match[1]}: {done.stderr.strip()}", flush=True)
        self.reply(200 if done.returncode == 0 else 500)

    def reply(self, code):
        self.send_response(code)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *args):
        pass


class Server(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 128


Server(("127.0.0.1", 9900), Handler).serve_forever()
