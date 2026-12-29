"""Serve the built demo on loopback, independent of OS MIME settings."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class Handler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        ".js": "text/javascript",
        ".mjs": "text/javascript",
        ".css": "text/css",
    }


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1] / "_build/pages"
    if not (root / "index.html").is_file():
        raise SystemExit("Run python site/build.py first")
    with ThreadingHTTPServer(("127.0.0.1", 8000), partial(Handler, directory=root)) as server:
        print("http://127.0.0.1:8000/")
        server.serve_forever()
