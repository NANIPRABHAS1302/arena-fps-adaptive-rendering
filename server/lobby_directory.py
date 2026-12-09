#!/usr/bin/env python3
"""Zero-dependency ARENA X Online Lobby Directory REST Service (port 8085).

Endpoints:
  POST /api/rooms/register     Register/refresh a dedicated server heartbeat (TTL 15s)
  GET  /api/rooms              List all live dedicated servers (pruning expired rooms)
  GET  /api/rooms/<room_code>  Resolve a room code to server connection metadata
  GET  /health                 Service health and live room count
"""

from __future__ import annotations

import argparse
import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

ROOM_TTL_SEC = 15.0
_LOCK = threading.Lock()
_ROOMS: dict[str, dict[str, Any]] = {}


def _prune_expired_locked(now: float) -> None:
    expired = [code for code, rec in _ROOMS.items() if now - rec.get("last_seen", 0.0) > ROOM_TTL_SEC]
    for code in expired:
        del _ROOMS[code]


def _public_room(rec: dict[str, Any]) -> dict[str, Any]:
    return {
        "room_code": rec["room_code"],
        "region": rec["region"],
        "host": rec["host"],
        "port": rec["port"],
        "mode": rec["mode"],
        "players": rec["players"],
        "max_players": rec["max_players"],
        "state": rec["state"],
        "seed": rec["seed"],
    }


class LobbyDirectoryHandler(BaseHTTPRequestHandler):
    """HTTP JSON request handler for dedicated server registration and room lookup."""

    def log_message(self, format: str, *args: Any) -> None:
        print(f"[LobbyDirectory] {self.address_string()} - {format % args}", flush=True)

    def _send_json(self, status_code: int, payload: dict[str, Any]) -> None:
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(status_code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self) -> None:
        path = self.path.split("?", 1)[0].rstrip("/")
        now = time.monotonic()

        if path == "/health":
            with _LOCK:
                _prune_expired_locked(now)
                count = len(_ROOMS)
            self._send_json(200, {"status": "ok", "active_rooms": count, "ttl_sec": ROOM_TTL_SEC})
            return

        if path == "/api/rooms":
            with _LOCK:
                _prune_expired_locked(now)
                rooms = [_public_room(rec) for rec in _ROOMS.values()]
            self._send_json(200, {"rooms": rooms, "count": len(rooms)})
            return

        if path.startswith("/api/rooms/"):
            code = path[len("/api/rooms/"):].strip().upper()
            with _LOCK:
                _prune_expired_locked(now)
                rec = _ROOMS.get(code)
            if rec is None:
                self._send_json(404, {"error": f"Room code '{code}' not found or expired."})
                return
            self._send_json(200, _public_room(rec))
            return

        self._send_json(404, {"error": "Endpoint not found."})

    def do_POST(self) -> None:
        path = self.path.split("?", 1)[0].rstrip("/")
        if path != "/api/rooms/register":
            self._send_json(404, {"error": "Endpoint not found."})
            return

        content_len = int(self.headers.get("Content-Length", "0"))
        if content_len <= 0 or content_len > 65536:
            self._send_json(400, {"error": "Invalid JSON body length."})
            return

        try:
            data = json.loads(self.rfile.read(content_len).decode("utf-8"))
        except (ValueError, UnicodeDecodeError):
            self._send_json(400, {"error": "Malformed JSON payload."})
            return

        room_code = str(data.get("room_code", "")).strip().upper()
        if not room_code:
            self._send_json(400, {"error": "Missing required field 'room_code'."})
            return

        now = time.monotonic()
        client_ip = self.client_address[0]
        record = {
            "room_code": room_code,
            "region": str(data.get("region", "LOCAL")).upper(),
            "host": str(data.get("host", client_ip)).strip() or client_ip,
            "port": int(data.get("port", 7777)),
            "mode": str(data.get("mode", "SOLO")).upper(),
            "players": int(data.get("players", 0)),
            "max_players": int(data.get("max_players", 10)),
            "state": str(data.get("state", "LOBBY")).upper(),
            "seed": int(data.get("seed", 42)),
            "last_seen": now,
        }
        with _LOCK:
            _prune_expired_locked(now)
            _ROOMS[room_code] = record
        self._send_json(200, {"status": "registered", "room": _public_room(record)})


def main() -> None:
    parser = argparse.ArgumentParser(description="ARENA X Online Lobby Directory REST service.")
    parser.add_argument("--host", default="0.0.0.0", help="Bind interface (default: 0.0.0.0)")
    parser.add_argument("--port", type=int, default=8085, help="HTTP port (default: 8085)")
    args = parser.parse_args()

    server = ThreadingHTTPServer((args.host, args.port), LobbyDirectoryHandler)
    print(f"[ARENA X LobbyDirectory] Listening on http://{args.host}:{args.port} (TTL={ROOM_TTL_SEC}s)", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n[ARENA X LobbyDirectory] Shutting down...", flush=True)
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
