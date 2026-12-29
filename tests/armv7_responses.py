#!/usr/bin/env python3
"""serve the armv7 response test on localhost for an SSH reverse tunnel"""

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlsplit(self.path)
        if url.path == "/webfont.ttf":
            data = (Path(__file__).resolve().parents[1] / "app/JetBrainsMono-Regular.ttf").read_bytes()
            kind = "font/ttf"
        elif url.path == "/chunk.js":
            index = url.query
            if not index.isascii() or not index.isdigit() or len(index) > 3 or int(index) >= 312:
                self.send_error(400)
                return
            data = (f"chunks[{int(index)}]++;/*" + "x" * 32768 + "*/").encode()
            kind = "application/javascript"
        elif url.path not in ("/landscape.html", "/armv7-responses.html", "/font-frames.html", "/armv7-input.html", "/rendering.html"):
            self.send_error(404)
            return
        elif url.query.startswith("stream="):
            index = url.query[7:]
            if not index.isascii() or not index.isdigit() or len(index) > 2 or int(index) >= 32:
                self.send_error(400)
                return
            data = (bytes(range(256)) * 2050)[int(index):int(index) + 524289]
            kind = "application/octet-stream"
        else:
            data = Path(__file__).with_name(url.path[1:]).read_bytes()
            kind = "text/html"
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", 49377), Handler).serve_forever()
