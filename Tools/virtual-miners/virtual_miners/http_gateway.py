"""Loopback-only gateway to a fixed guest port forward.

This forwards selected HTTP GET calls, plus the two documented ThorOS writes, to the emulator's host-forward listener on
127.0.0.1. It is not a general proxy and never accepts a target host, port,
URL, path prefix, or forwarding header from an HTTP client. No secrets or
response bodies are logged. WebSocket forwarding is intentionally unsupported.
"""

from __future__ import annotations

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import http.client
import json
import math
from typing import Any
from urllib.parse import urlsplit


THOR_CONFIG_PATH = "/v2/miner/config"
THOR_REBOOT_PATH = "/v2/device/reboot"
JSON_CONTENT_TYPE = "application/json"

# Verified as GET routes in ESP-Miner v2.15.4 main/http_server/openapi.yaml.
# Exclude logs and Wi-Fi scan. The info response itself may contain sensitive
# device configuration, so callers must handle it as sensitive data.
# ThorOS read routes are from the official THOR API Reference V1.0.0 (sections 1-2).
READ_ONLY_PATHS = frozenset({
    "/api/system/info", "/api/system/statistics",
    "/v2/device/info", "/v2/device/status", "/v2/miner/status", THOR_CONFIG_PATH,
})

# Exact ThorOS write routes (THOR API Reference V1.0.0 sections 2.2 and 1.3).
# Only these method/path pairs are relayed, with a bounded JSON body or none.
WRITE_ROUTES = {
    ("PUT", THOR_CONFIG_PATH): True,   # JSON body required
    ("POST", THOR_REBOOT_PATH): False,  # no body
}
MAX_WRITE_BODY_BYTES = 16 * 1024


class GatewayServer(ThreadingHTTPServer):
    """Synchronously bound server whose lifecycle remains supervisor-owned."""

    def __init__(self, address: tuple[str, int], handler: type[BaseHTTPRequestHandler]):
        super().__init__(address, handler)
        self.daemon_threads = True

    @property
    def base_url(self) -> str:
        return f"http://127.0.0.1:{self.server_address[1]}"

    def __enter__(self) -> "GatewayServer":
        return self

    def __exit__(self, *_: object) -> None:
        self.server_close()


class LoopbackHandler(BaseHTTPRequestHandler):
    """Require an explicit local authority before serving an HTTP request."""

    def parse_request(self) -> bool:
        if not super().parse_request():
            return False
        port = self.server.server_address[1]
        hosts = self.headers.get_all("Host", [])
        allowed_hosts = {f"127.0.0.1:{port}", f"localhost:{port}"}
        if port == 80:
            allowed_hosts.update(("127.0.0.1", "localhost"))
        if len(hosts) == 1 and hosts[0].lower() in allowed_hosts:
            return True
        self.close_connection = True
        self.send_error(403, "Loopback host required")
        return False

    def allows_write_origin(self) -> bool:
        origins = self.headers.get_all("Origin", [])
        if not origins:
            return True
        if len(origins) != 1:
            return False
        try:
            origin = urlsplit(origins[0])
        except ValueError:
            return False
        # The listener serves HTTP only on loopback. Reject any other authority
        # or a value that carries components other than the scheme and authority.
        return (
            origin.scheme == "http"
            and origin.netloc.lower() == self.headers["Host"].lower()
            and not (origin.path or origin.query or origin.fragment)
            and origin.geturl() == origins[0]
        )


def _validate_limits(port: int, guest_port: int, timeout_seconds: float, max_response_bytes: int) -> None:
    if isinstance(port, bool) or not isinstance(port, int) or not 0 <= port <= 65535:
        raise ValueError("port must be an integer from 0 to 65535")
    if isinstance(guest_port, bool) or not isinstance(guest_port, int) or not 1 <= guest_port <= 65535:
        raise ValueError("guest_port must be an integer from 1 to 65535")
    if isinstance(timeout_seconds, bool) or not isinstance(timeout_seconds, (int, float)) or not math.isfinite(timeout_seconds) or not 0 < timeout_seconds <= 30:
        raise ValueError("timeout_seconds must be a finite number greater than 0 and at most 30")
    if isinstance(max_response_bytes, bool) or not isinstance(max_response_bytes, int) or not 1 <= max_response_bytes <= 16 * 1024 * 1024:
        raise ValueError("max_response_bytes must be an integer from 1 byte to 16 MiB")


def _read_guest_response(response: http.client.HTTPResponse, limit: int) -> tuple[int, bytes]:
    if 300 <= response.status < 400:
        return 502, b'{"error":"upstream_redirect_rejected"}'
    declared_length = response.getheader("Content-Length")
    if declared_length is not None:
        try:
            if int(declared_length) > limit:
                return 502, b'{"error":"upstream_response_too_large"}'
        except ValueError:
            return 502, b'{"error":"invalid_upstream_response"}'
    body = response.read(limit + 1)
    if len(body) > limit:
        return 502, b'{"error":"upstream_response_too_large"}'
    return response.status, body


def _write_length(value: str) -> int:
    digits = value.lstrip("0") or "0"
    if not value.isascii() or not value.isdecimal() or len(digits) > len(str(MAX_WRITE_BODY_BYTES)):
        return MAX_WRITE_BODY_BYTES + 1
    return int(digits)


def make_gateway(
    port: int,
    guest_port: int,
    *,
    timeout_seconds: float = 2.0,
    max_response_bytes: int = 1_048_576,
) -> GatewayServer:
    """Bind to loopback and relay to the trusted emulator port supplied by the supervisor."""
    _validate_limits(port, guest_port, timeout_seconds, max_response_bytes)

    server = GatewayServer(("127.0.0.1", port), GatewayHandler)
    server.guest_port = guest_port
    server.timeout_seconds = timeout_seconds
    server.max_response_bytes = max_response_bytes
    return server


class GatewayHandler(LoopbackHandler):
    def setup(self) -> None:
        super().setup()
        self.connection.settimeout(self.server.timeout_seconds)
    def log_message(self, _format: str, *_args: Any) -> None:
        return
    def _reply(
        self,
        status: int,
        body: bytes = b"",
        *,
        allow: str | None = None,
    ) -> None:
        self.close_connection = True
        self.send_response(status)
        self.send_header("Content-Type", JSON_CONTENT_TYPE)
        if allow is not None:
            self.send_header("Allow", allow)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if body:
            self.wfile.write(body)
    def do_GET(self) -> None:
        if self.path not in READ_ONLY_PATHS:
            self._reply(404, b'{"error":"not_found"}')
            return
        if self.headers.get("Transfer-Encoding") or self.headers.get("Content-Length", "0") not in ("", "0"):
            self._reply(400, b'{"error":"request_body_not_allowed"}')
            return
        self._forward("GET", None)
    def _forward(self, method: str, body: bytes | None) -> None:
        connection = http.client.HTTPConnection(
            "127.0.0.1", self.server.guest_port, timeout=self.server.timeout_seconds,
        )
        try:
            # No inbound headers, credentials or Host are relayed. Only a
            # validated JSON body on an exact write route is forwarded.
            headers = {"Accept": JSON_CONTENT_TYPE}
            if body is not None:
                headers["Content-Type"] = JSON_CONTENT_TYPE
            connection.request(method, self.path, body=body, headers=headers)
            status, payload = _read_guest_response(connection.getresponse(), self.server.max_response_bytes)
            # This route is documented as JSON. Keep the guest payload
            # bytes unchanged while avoiding reflection of arbitrary headers.
            self._reply(status, payload)
        except (OSError, http.client.HTTPException):
            self._reply(502, b'{"error":"guest_unavailable"}')
        finally:
            connection.close()
    def _write(self, method: str) -> None:
        needs_body = WRITE_ROUTES.get((method, self.path))
        if needs_body is None:
            self._deny()
            return
        if not self.allows_write_origin():
            self._reply(403, b'{"error":"cross_origin_write_rejected"}')
            return
        if self.headers.get("Transfer-Encoding"):
            self._reply(400, b'{"error":"chunked_body_not_allowed"}')
            return
        length = _write_length(self.headers.get("Content-Length", "0") or "0")
        if length > MAX_WRITE_BODY_BYTES:
            self._reply(413, b'{"error":"request_body_too_large"}')
            return
        raw = self.rfile.read(length)
        if not needs_body:
            if raw:
                self._reply(400, b'{"error":"request_body_not_allowed"}')
                return
            self._forward(method, None)
            return
        try:
            parsed = json.loads(raw)
        except ValueError:
            parsed = None
        if not isinstance(parsed, dict) or not parsed:
            self._reply(400, b'{"error":"json_object_required"}')
            return
        self._forward(method, json.dumps(parsed).encode())
    def do_PUT(self) -> None:
        self._write("PUT")
    def do_POST(self) -> None:
        self._write("POST")
    def _deny(self) -> None:
        allow = {THOR_CONFIG_PATH: "GET, PUT", THOR_REBOOT_PATH: "POST"}.get(self.path, "GET")
        self._reply(405, b'{"error":"method_not_allowed"}', allow=allow)
    do_HEAD = _deny
    do_PATCH = _deny
    do_DELETE = _deny
    do_OPTIONS = _deny
    do_CONNECT = _deny
    do_TRACE = _deny
