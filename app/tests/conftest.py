import os
import sys
import threading

import pytest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from server import build_config, create_server  # noqa: E402

ENV_SECRET = "env-secret-do-not-log"
FILE_SECRET = b"file-secret-do-not-log"


@pytest.fixture
def secret_file(tmp_path):
    path = tmp_path / "demo_secret"
    path.write_bytes(FILE_SECRET)
    return str(path)


@pytest.fixture
def run_server(secret_file):
    """Start the app on an ephemeral port with a known env secret."""
    env = {
        "APP_VERSION": "v1.0.0",
        "WELCOME_MESSAGE": "Hello Universe",
        "DOCKER_HOST_NAME": "docker-01",
        "DEMO_SECRET": ENV_SECRET,
        "DEMO_SECRET_FILE": secret_file,
    }
    config = build_config(env)
    server = create_server(config, port=0)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        yield server
    finally:
        server.shutdown()
        server.server_close()
        thread.join(timeout=5)


def url_for(server, path):
    return f"http://127.0.0.1:{server.server_port}{path}"


def fetch(url):
    from urllib.request import urlopen

    with urlopen(url, timeout=5) as response:
        return response.status, dict(response.headers), response.read()
