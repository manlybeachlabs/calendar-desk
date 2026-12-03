#!/usr/bin/env python3
"""A small local download server for the resume proof: serves one file with Range support, slowly, and logs every request's Range header.
Usage: range-server.py PORT FILE LOGFILE [BYTES_PER_SECOND]. /?product=... answers 302 to /firefox.dmg (like download.mozilla.org)."""
import sys, os, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

port, path, log = int(sys.argv[1]), sys.argv[2], sys.argv[3]
rate = int(sys.argv[4]) if len(sys.argv) > 4 else 2_000_000
size = os.path.getsize(path)

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *a): pass
    def note(self, text):
        with open(log, "a") as f: f.write(text + "\n")
    def do_HEAD(self): self.serve(head=True)
    def do_GET(self): self.serve(head=False)
    def serve(self, head):
        if not self.path.startswith("/firefox.dmg"):
            self.note(f"{self.command} redirect"); self.send_response(302)
            self.send_header("Location", f"http://127.0.0.1:{port}/firefox.dmg"); self.send_header("Content-Length", "0"); self.end_headers(); return
        rng = self.headers.get("Range")
        start = int(rng.split("=")[1].split("-")[0]) if rng else 0
        self.note(f"{self.command} file range={rng or '-'}")
        if start >= size: self.send_response(416); self.send_header("Content-Length", "0"); self.end_headers(); return
        self.send_response(206 if rng else 200)
        self.send_header("Accept-Ranges", "bytes"); self.send_header("Content-Length", str(size - start))
        if rng: self.send_header("Content-Range", f"bytes {start}-{size-1}/{size}")
        self.end_headers()
        if head: return
        try:
            with open(path, "rb") as f:
                f.seek(start)
                while True:
                    b = f.read(rate // 10)
                    if not b: break
                    self.wfile.write(b); self.wfile.flush(); time.sleep(0.1)
        except (BrokenPipeError, ConnectionResetError): pass

ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
