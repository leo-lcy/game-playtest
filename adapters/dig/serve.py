"""Serve the local Godot demo and forward direction decisions to Jev."""

import argparse
import getpass
import json
import math
import os
import webbrowser
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen


from player_harness import build_request
from datetime import datetime
from time import perf_counter

WEB = Path(__file__).resolve().parent / "web"


def jev_choice(key, state):
    payload = build_request(state)
    actions = payload["questions"]["action"]["criteria"]
    request = Request(
        "https://api.typesafe.ai/v1/systemone",
        data=json.dumps(payload, ensure_ascii=False).encode(),
        headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json", "TypeSafe-Danger-Zone-Images": "true"},
    )
    with urlopen(request, timeout=15) as response:
        result = json.load(response)
    answer = result["answers"]["action"]
    probabilities = {name: float(answer["probabilities"][name]) for name in actions}
    if answer["choice"] not in actions or any(
        not math.isfinite(p) or not 0 <= p <= 1 for p in probabilities.values()
    ):
        raise ValueError("Unexpected Jev response")
    return {
        "choice": answer["choice"],
        "probabilities": probabilities,
        "model": result["model"],
        "source": "jev",
        "labels": actions,
    }


def preview_choice(state):
    actions = build_request(state)["questions"]["action"]["criteria"]
    choice = "right_fire"
    return {"choice": choice, "labels": actions, "probabilities": {
        name: float(name == choice) for name in actions}, "model": "Local simulation", "source": "preview"}


class DemoHandler(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm"}

    def _json(self, status, payload):
        body = json.dumps(payload, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/api/status":
            self._json(200, {"source": "preview" if self.server.preview else "jev"})
        else:
            super().do_GET()

    def do_POST(self):
        if self.path not in ("/api/decision", "/api/trace"):
            self._json(404, {"error": "Unknown endpoint."})
            return
        port = self.server.server_port
        hosts = {f"127.0.0.1:{port}", f"localhost:{port}"}
        host = self.headers.get("Host")
        origin = self.headers.get("Origin")
        if host not in hosts or origin not in (None, f"http://{host}"):
            self._json(403, {"error": "Use the local demo page."})
            return
        try:
            size = int(self.headers.get("Content-Length", "0"))
            if self.headers.get_content_type() != "application/json" or not 0 < size <= 400000:
                raise ValueError()
            state = json.loads(self.rfile.read(size))
            if self.path == "/api/trace":
                if state.get("event") not in ("step", "end", "error"):
                    raise ValueError()
                with self.server.log.open("a", encoding="utf-8") as log:
                    log.write(json.dumps({"time": datetime.now().isoformat(), **state}, ensure_ascii=False) + "\n")
                self._json(200, {})
                return
            build_request(state)
        except (ValueError, TypeError, KeyError, AttributeError):
            self._json(400, {"error": "Invalid state or actions."})
            return

        started = perf_counter()
        try:
            result = preview_choice(state) if self.server.preview else jev_choice(self.server.key, state)
        except HTTPError as error:
            self._json(502, {"error": f"Jev HTTP {error.code}. Check credentials or quota."})
            return
        except (URLError, TimeoutError, ValueError, KeyError, TypeError):
            self._json(502, {"error": "Invalid Jev response. Check connectivity."})
            return
        result["latency_ms"] = round((perf_counter() - started) * 1000)
        self._json(200, result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", action="store_true", help="Show clearly labeled mock probabilities.")
    parser.add_argument("--open", action="store_true", help="Open the demo in the default browser.")
    parser.add_argument("--port", type=int, default=0, help="Local port (default: choose a free port).")
    args = parser.parse_args()
    key = os.environ.get("TYPESAFE_API_KEY", "").strip()
    if not key and not args.preview:
        try:
            key = getpass.getpass("TypeSafe API key (hidden, empty to exit): ").strip()
        except (EOFError, KeyboardInterrupt):
            return
    if not key and not args.preview:
        return
    with ThreadingHTTPServer(("127.0.0.1", args.port), partial(DemoHandler, directory=str(WEB))) as server:
        server.preview = args.preview
        folder = WEB.parent / "logs"
        folder.mkdir(exist_ok=True)
        server.log = folder / datetime.now().strftime("dig-submission-%Y%m%d-%H%M%S-%f.jsonl")
        server.key = key
        url = f"http://127.0.0.1:{server.server_port}/"
        print(f"{'Preview' if server.preview else 'Jev API'} - {url}", flush=True)
        if args.open:
            webbrowser.open(url)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
