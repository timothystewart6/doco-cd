#!/usr/bin/env python3
"""gitops-demo: tiny stdlib HTTP app for the doco-cd GitOps demo.

Serves the rendered UI at /, a health probe at /healthz, and a restricted
JSON payload at /info. Python 3.12 stdlib only, no Docker socket access.
The secret is only ever exposed as a truncated SHA-256 fingerprint.
"""

from __future__ import annotations

import colorsys
import hashlib
import json
import os
import socket
import sys
from datetime import datetime, timezone
from html import escape
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from string import Template
from typing import Mapping
from urllib.parse import urlparse

APP_NAME = "gitops-demo"
DEFAULT_PORT = 8080
DEFAULT_WELCOME_MESSAGE = "Hello World"
DEFAULT_DOCKER_HOST_NAME = "docker-01"
DEFAULT_SECRET_FILE = "/run/secrets/demo_secret"

# Stable version-to-palette table, shared with docs/architecture.md.
STABLE_PALETTES: dict[str, dict[str, str]] = {
    "v1.0.0": {"name": "blue", "from": "#0b1e4b", "to": "#1d4ed8"},
    "v1.1.0": {"name": "green", "from": "#052e16", "to": "#15803d"},
    "v1.2.0": {"name": "purple", "from": "#3b0764", "to": "#7e22ce"},
    "v1.3.0": {"name": "amber", "from": "#451a03", "to": "#b45309"},
}

# Captured once at process start, ISO-8601 UTC.
STARTED_AT = datetime.now(timezone.utc).isoformat(timespec="seconds")

INFO_KEYS = (
    "version",
    "docker_host_name",
    "container_hostname",
    "container_ip",
    "started_at",
    "secret_fingerprint",
)

_APP_DIR = os.path.dirname(os.path.abspath(__file__))
TEMPLATE_PATH = os.path.join(_APP_DIR, "template.html")
STATIC_DIR = os.path.join(_APP_DIR, "static")


def resolve_secret_bytes(
    secret: str | None = None, secret_file: str | None = None
) -> bytes | None:
    """Return raw secret bytes. DEMO_SECRET env wins; empty means unset."""
    if secret:
        return secret.encode("utf-8")
    if not secret_file:
        return None
    try:
        with open(secret_file, "rb") as handle:
            data = handle.read()
    except OSError:
        # Observe misconfiguration without ever logging secret material.
        print(f"DEMO_SECRET_FILE is set but not readable: {secret_file}", file=sys.stderr)
        return None
    return data or None


def secret_fingerprint(raw: bytes | None) -> str | None:
    """sha256:<first 12 hex chars> of the raw secret bytes, else None."""
    if raw is None:
        return None
    return "sha256:" + hashlib.sha256(raw).hexdigest()[:12]


def _hsl_hex(hue: float, saturation: float, lightness: float) -> str:
    red, green, blue = colorsys.hls_to_rgb(hue, lightness, saturation)
    return "#{:02x}{:02x}{:02x}".format(
        round(red * 255), round(green * 255), round(blue * 255)
    )


def palette_for(version: str) -> dict[str, str]:
    """Deterministic palette: stable table first, hash-based fallback after.

    The publish workflow passes APP_VERSION without the leading "v" (see
    publish-images.yml), so the stable-table lookup also accepts the plain
    numeric form. The hash fallback always runs on the original string.
    """
    normalized = version[1:] if version[:1] == "v" and version[1:2].isdigit() else version
    lookup_key = "v" + normalized
    if lookup_key in STABLE_PALETTES:
        return dict(STABLE_PALETTES[lookup_key])
    digest = hashlib.sha256(version.encode("utf-8")).hexdigest()
    hue = int(digest[:8], 16) / 0xFFFFFFFF
    saturation = 0.55 + (int(digest[8:16], 16) / 0xFFFFFFFF) * 0.35
    return {
        "name": "custom",
        "from": _hsl_hex(hue, saturation, 0.14),
        "to": _hsl_hex(hue, saturation, 0.40),
    }


def build_config(env: Mapping[str, str] | None = None) -> dict[str, object]:
    env = os.environ if env is None else env
    secret_file = env.get("DEMO_SECRET_FILE", DEFAULT_SECRET_FILE)
    raw = resolve_secret_bytes(env.get("DEMO_SECRET"), secret_file)
    hostname = socket.gethostname()
    try:
        container_ip = socket.gethostbyname(hostname)
    except OSError:
        container_ip = "unavailable"
    return {
        "version": env.get("APP_VERSION", "dev"),
        "welcome_message": env.get("WELCOME_MESSAGE") or DEFAULT_WELCOME_MESSAGE,
        "docker_host_name": env.get("DOCKER_HOST_NAME") or DEFAULT_DOCKER_HOST_NAME,
        "container_hostname": hostname,
        "container_ip": container_ip,
        "started_at": STARTED_AT,
        "secret_fingerprint": secret_fingerprint(raw),
    }


def info_payload(config: Mapping[str, object]) -> dict[str, object]:
    """The /info body: exactly the six contracted keys, nothing else."""
    return {key: config[key] for key in INFO_KEYS}


def _secret_block(configured: bool, fingerprint: object) -> str:
    """Render the secret fingerprint line or the unconfigured placeholder."""
    if configured:
        return (
            '<p class="mt-3 break-all font-mono text-base font-semibold sm:text-lg">'
            + escape(str(fingerprint))
            + "</p>"
        )
    return '<p class="mt-3 text-sm text-white/75">Not configured</p>'


def render_html(config: Mapping[str, object], palette: Mapping[str, str], template: str) -> str:
    fingerprint = config["secret_fingerprint"]
    configured = fingerprint is not None
    values = {
        "app_name": escape(APP_NAME),
        "version": escape(str(config["version"])),
        "welcome_message": escape(str(config["welcome_message"])),
        "docker_host_name": escape(str(config["docker_host_name"])),
        "container_hostname": escape(str(config["container_hostname"])),
        "container_ip": escape(str(config["container_ip"])),
        "started_at": escape(str(config["started_at"])),
        "palette_name": escape(palette["name"]),
        "grad_from": escape(palette["from"]),
        "grad_to": escape(palette["to"]),
        "secret_fingerprint": escape(str(fingerprint)),
        "secret_lines": _secret_block(configured, fingerprint),
    }
    return Template(template).safe_substitute(values)


class AppHandler(BaseHTTPRequestHandler):
    config: Mapping[str, object] = {}
    palette: Mapping[str, str] = {}
    template: str = ""

    def _send(self, status: int, body: bytes, content_type: str) -> None:
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_HEAD(self) -> None:  # noqa: N802 (http.server naming)
        path = urlparse(self.path).path
        if path in ("/", "/healthz", "/info", "/static/styles.css"):
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", "0")
            self.end_headers()
        else:
            self.send_response(404)
            self.send_header("Content-Length", "0")
            self.end_headers()

    def do_GET(self) -> None:  # noqa: N802 (http.server naming)
        path = urlparse(self.path).path
        if path == "/":
            html = render_html(self.config, self.palette, self.template)
            self._send(200, html.encode("utf-8"), "text/html; charset=utf-8")
        elif path == "/healthz":
            self._send(200, b"ok", "text/plain; charset=utf-8")
        elif path == "/info":
            payload = json.dumps(info_payload(self.config), indent=2)
            self._send(200, payload.encode("utf-8"), "application/json")
        elif path == "/static/styles.css":
            css_path = os.path.join(STATIC_DIR, "styles.css")
            try:
                with open(css_path, "rb") as handle:
                    css = handle.read()
            except OSError:
                self._send(404, b"not found", "text/plain; charset=utf-8")
                return
            self._send(200, css, "text/css; charset=utf-8")
        else:
            self._send(404, b"not found", "text/plain; charset=utf-8")


def create_server(config: Mapping[str, object], port: int = DEFAULT_PORT) -> ThreadingHTTPServer:
    with open(TEMPLATE_PATH, encoding="utf-8") as handle:
        template = Template(handle.read())
    handler = type(
        "ConfiguredAppHandler",
        (AppHandler,),
        {
            "config": config,
            "palette": palette_for(str(config["version"])),
            "template": template.template,
        },
    )
    return ThreadingHTTPServer(("", port), handler)


def main() -> None:
    config = build_config()
    server = create_server(config, port=int(os.environ.get("PORT", DEFAULT_PORT)))
    print(f"{APP_NAME} {config['version']} listening on :{server.server_port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
