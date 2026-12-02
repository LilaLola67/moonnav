"""Build the MoonBit browser kernel and optionally serve the local viewer."""
import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]


class ViewerHandler(SimpleHTTPRequestHandler):
    # Windows registry MIME associations can otherwise override .mjs to a
    # non-JavaScript media type, which module Workers correctly refuse.
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map,
                      ".js": "text/javascript", ".mjs": "text/javascript",
                      ".css": "text/css"}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--serve", action="store_true")
    parser.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()
    subprocess.run(["moon", "build", "web/api", "--release", "--target", "js", "--deny-warn"], cwd=ROOT, check=True)
    source = ROOT / "_build/js/release/build/web/api/api.js"
    destination = ROOT / "viewer/generated/moonnav.mjs"
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, destination)
    print("Built the MoonBit viewer kernel.", flush=True)
    if args.serve:
        handler = partial(ViewerHandler, directory=str(ROOT / "viewer"))
        server = ThreadingHTTPServer(("127.0.0.1", args.port), handler)
        print(f"Viewer: http://127.0.0.1:{args.port}", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
        finally:
            server.server_close()


if __name__ == "__main__":
    main()
