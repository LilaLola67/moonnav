"""Check browser module delivery even with a conflicting OS MIME association."""
from functools import partial
from http.server import ThreadingHTTPServer
import mimetypes
import threading
from urllib.request import urlopen

from build_viewer import ROOT, ViewerHandler


class QuietHandler(ViewerHandler):
    def log_message(self, *args):
        pass


def main():
    mimetypes.add_type("text/plain", ".mjs")
    server = ThreadingHTTPServer(("127.0.0.1", 0), partial(QuietHandler, directory=str(ROOT/"viewer")))
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        for path, media_type in (("/", "text/html"), ("/app.js", "text/javascript"), ("/worker.js", "text/javascript"), ("/generated/moonnav.mjs", "text/javascript"), ("/style.css", "text/css")):
            with urlopen(f"http://127.0.0.1:{server.server_port}{path}", timeout=10) as response:
                assert response.status == 200
                assert response.headers.get_content_type() == media_type, path
                assert len(response.read()) > 100, path
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)
    print("Viewer HTTP entry points and JavaScript module MIME types passed.")


if __name__ == "__main__":
    main()
