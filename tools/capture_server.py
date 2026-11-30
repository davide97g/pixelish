# Server locale per le catture dal browser senza finestra: serve build/web e scrive nel progetto le immagini
# che il gioco manda (POST /save?path=build/...). POST /done scrive build/.capture_done.
# Uso: python3 tools/capture_server.py <porta>   (dalla cartella del progetto)
import http.server, os, sys, urllib.parse

ROOT = os.getcwd()
WEB = os.path.join(ROOT, "build", "web")


class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=WEB, **k)

    def log_message(self, *a):
        pass

    def do_POST(self):
        u = urllib.parse.urlparse(self.path)
        n = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(n)
        if u.path == "/save":
            rel = urllib.parse.parse_qs(u.query).get("path", [""])[0]
            full = os.path.normpath(os.path.join(ROOT, rel))
            ok = rel and (full.startswith(os.path.join(ROOT, "build") + os.sep) or full.startswith(os.path.join(ROOT, "itch") + os.sep))
            if ok:
                os.makedirs(os.path.dirname(full), exist_ok=True)
                with open(full, "wb") as f:
                    f.write(body)
        elif u.path == "/done":
            open(os.path.join(ROOT, "build", ".capture_done"), "w").close()
        self.send_response(200)
        self.end_headers()


http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
