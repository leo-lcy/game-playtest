"""Serve the local Godot demo and forward stamp decisions to Jev."""

import argparse
import getpass
import json
import math
import os
import socket
import ssl
import time
import webbrowser
from datetime import datetime
from functools import partial
from http.client import HTTPException, HTTPSConnection, RemoteDisconnected, IncompleteRead
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Lock
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import Request, getproxies, proxy_bypass, urlopen

from player_harness import ACTIONS, INSTRUCTIONS, build_jev_request, visible_state


PROJECT = Path(__file__).resolve().parent
WEB = PROJECT / "web"


HOST = "api.typesafe.ai"
PATH = "/v1/systemone"


class JevTransport:
    def __init__(self):
        self.connection = None
        self.lock = Lock()
        self.context = ssl.create_default_context()
        self.proxy = None if proxy_bypass(HOST) else getproxies().get("https")

    def connect(self):
        if self.proxy:
            address = urlsplit(self.proxy)
            conn = HTTPSConnection(address.hostname, address.port or 80, timeout=10, context=self.context)
            conn.set_tunnel(HOST, 443)
        else:
            conn = HTTPSConnection(HOST, timeout=10, context=self.context)
        self.connection = conn
        conn.connect()
        conn.sock.settimeout(30)

    def post(self, key, payload):
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        headers = {"Authorization": f"Bearer {key}", "Content-Type": "application/json"}
        # Preserve the platform handler for authenticated or non-HTTP proxies.
        if self.proxy:
            proxy = urlsplit(self.proxy)
            if proxy.scheme != "http" or proxy.username is not None:
                request = Request("https://" + HOST + PATH, body, headers)
                with urlopen(request, timeout=30) as response:
                    return json.load(response)

        with self.lock:
            for attempt in range(2):
                phase = "connecting"
                started = time.monotonic()
                try:
                    if self.connection is None:
                        self.connect()
                    phase = "sending request"
                    self.connection.request("POST", PATH, body, headers)
                    phase = "waiting for reply"
                    response = self.connection.getresponse()
                    raw = response.read()
                    if self.connection.sock is None:
                        self.connection = None
                    if response.status >= 300:
                        raise HTTPError("https://" + HOST + PATH, response.status, response.reason, response.headers, None)
                    return json.loads(raw)
                except (socket.timeout, TimeoutError, ConnectionError, ssl.SSLEOFError, ssl.SSLZeroReturnError, RemoteDisconnected, IncompleteRead) as error:
                    elapsed = time.monotonic() - started
                    print(f"Jev {phase} - attempt {attempt + 1} - {type(error).__name__} - {elapsed:.1f}s", flush=True)
                    self.close()
                    if attempt:
                        raise
                except Exception:
                    self.close()
                    raise

    def close(self):
        if self.connection is not None:
            self.connection.close()
            self.connection = None


class DecisionFormatError(ValueError):
    pass


def valid_key_text(key):
    return bool(key) and key.isascii() and key.isprintable() and not any(c.isspace() for c in key)


def jev_choice(key, state, transport):
    payload = build_jev_request(state)
    result = transport.post(key, payload)
    try:
        answer = result["answers"]["stamp"]
        choice = answer["choice"]
        raw = answer["probabilities"]
        model = result["model"]
    except (KeyError, TypeError):
        raise DecisionFormatError("Missing action, probabilities or model") from None
    actions = payload["questions"]["stamp"]["criteria"]
    if not isinstance(choice, str) or choice not in actions:
        raise DecisionFormatError("Unknown action")
    if not isinstance(raw, dict) or set(raw) != set(actions):
        raise DecisionFormatError("Action probabilities do not match options")
    try:
        probabilities = {name: float(raw[name]) for name in actions}
    except (TypeError, ValueError, OverflowError):
        raise DecisionFormatError("Non-numeric probability") from None
    if any(not math.isfinite(p) or not 0 <= p <= 1 for p in probabilities.values()):
        raise DecisionFormatError("Probability outside [0, 1]")
    return {
        "choice": choice,
        "probabilities": probabilities,
        "model": model,
        "source": "jev",
    }


def decision_error(error):
    if isinstance(error, DecisionFormatError):
        return str(error)
    if isinstance(error, UnicodeEncodeError):
        return "Invalid key encoding"
    if isinstance(error, HTTPError):
        return f"Jev HTTP {error.code}"
    cause = error.reason if isinstance(error, URLError) else error
    if isinstance(cause, (socket.timeout, TimeoutError)):
        return "Jev connection or response timed out"
    if isinstance(cause, ssl.SSLError):
        return "TLS connection failed"
    if isinstance(cause, socket.gaierror):
        return "Cannot resolve Jev host"
    if isinstance(error, (OSError, HTTPException)):
        return f"Connection failed ({type(cause).__name__})"
    if isinstance(error, (json.JSONDecodeError, UnicodeDecodeError)):
        return "Invalid JSON response"
    if isinstance(error, KeyError):
        return "Missing response field"
    return f"Decision failed ({type(error).__name__})"


def preview_choice(state):
    # Preview responses are separate from genuine decisions and their experience.
    choice = "deny" if state["recent"] and state["recent"][-1]["choice"] == "approve" else "approve"
    return {
        "choice": choice,
        "probabilities": {name: 0.7 if name == choice else 0.3 for name in ACTIONS},
        "model": "Local simulation",
        "source": "preview",
    }


def write_trace(server, entry):
    line = json.dumps({"time": datetime.now().astimezone().isoformat(), **entry}, ensure_ascii=False)
    with server.trace_lock, server.trace_path.open("a", encoding="utf-8") as log:
        log.write(line + "\n")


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
            self._json(200, {
                "source": "preview" if self.server.preview else "jev",
                "protocol": 3,
                "record_trace": True,
                "game": "border-check",
            })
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
            max_size = 65536 if self.path == "/api/trace" else 49152
            if self.headers.get_content_type() != "application/json" or not 0 < size <= max_size:
                raise ValueError()
            payload = json.loads(self.rfile.read(size))
            if self.path == "/api/trace":
                if not isinstance(payload, dict) or payload.get("event") not in ("step", "end", "request_error", "no_confirmation"):
                    raise ValueError()
            else:
                state = visible_state(payload)
        except (ValueError, TypeError, KeyError):
            self._json(400, {"error": "Invalid desk or session. Restart the demo."})
            return

        if self.path == "/api/trace":
            try:
                write_trace(self.server, payload)
            except OSError:
                self._json(500, {"error": "Cannot write local log."})
                return
            self.send_response(204)
            self.end_headers()
            return

        started = time.monotonic()
        try:
            result = preview_choice(state) if self.server.preview else jev_choice(self.server.key, state, self.server.transport)
        except (OSError, HTTPException, ValueError, KeyError, TypeError) as error:
            elapsed = round(time.monotonic() - started, 2)
            reason = decision_error(error)
            self.log_error("%s (%.2fs)", reason, elapsed)
            self._json(502, {"error": f"{reason} ({elapsed}s). Resume from this desk."})
            return
        self._json(200, result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", action="store_true", help="Show clearly labeled mock probabilities.")
    parser.add_argument("--open", action="store_true", help="Open the demo in the default browser.")
    parser.add_argument("--port", type=int, default=8770, help="Local port (default: 8770, keeps browser experience across restarts).")
    args = parser.parse_args()
    key = os.environ.get("TYPESAFE_API_KEY", "").strip()
    if not valid_key_text(key) and not args.preview:
        try:
            while not valid_key_text(key):
                key = getpass.getpass("TypeSafe API key (hidden, Ctrl+C to quit): ").strip()
                if not valid_key_text(key):
                    print("Enter the key only, without whitespace.", flush=True)
        except (EOFError, KeyboardInterrupt):
            return
    with ThreadingHTTPServer(("127.0.0.1", args.port), partial(DemoHandler, directory=str(WEB))) as server:
        server.preview = args.preview
        server.transport = JevTransport()
        server.key = key
        server.trace_lock = Lock()
        trace_dir = PROJECT / "logs"
        trace_dir.mkdir(exist_ok=True)
        server.trace_path = trace_dir / datetime.now().strftime("jev-%Y%m%d-%H%M%S-%f.jsonl")
        write_trace(server, {
            "event": "session",
            "source": "preview" if server.preview else "jev",
            "rules": INSTRUCTIONS,
            "actions": ACTIONS,
        })
        print(f"Session log - {server.trace_path}", flush=True)
        url = f"http://127.0.0.1:{server.server_port}/"
        print(f"{'Preview' if server.preview else 'Jev API'} - {url}", flush=True)
        if args.open:
            webbrowser.open(url)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
        finally:
            server.transport.close()


if __name__ == "__main__":
    main()
