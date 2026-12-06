import json
from datetime import datetime
from urllib.error import HTTPError

from conftest import ENV_SECRET, FILE_SECRET, fetch, url_for

from server import INFO_KEYS, secret_fingerprint


def test_healthz(run_server):
    status, headers, body = fetch(url_for(run_server, "/healthz"))
    assert status == 200
    assert body == b"ok"
    assert headers["Cache-Control"] == "no-store"


def test_info_has_exactly_contracted_keys(run_server):
    status, headers, body = fetch(url_for(run_server, "/info"))
    assert status == 200
    payload = json.loads(body)
    assert set(payload) == set(INFO_KEYS)
    assert payload["version"] == "v1.0.0"
    assert payload["docker_host_name"] == "docker-01"
    assert payload["container_hostname"]
    assert payload["container_ip"]
    assert payload["secret_fingerprint"] == secret_fingerprint(ENV_SECRET.encode())
    datetime.fromisoformat(payload["started_at"])  # valid ISO-8601
    assert payload["started_at"].endswith("+00:00")


def test_info_never_leaks_secret_or_raw_env(run_server):
    _, _, body = fetch(url_for(run_server, "/info"))
    text = body.decode()
    assert ENV_SECRET not in text
    assert FILE_SECRET.decode() not in text
    assert "DEMO_SECRET" not in text


def test_index_renders_ui_without_secret(run_server):
    status, headers, body = fetch(url_for(run_server, "/"))
    assert status == 200
    assert headers["Content-Type"].startswith("text/html")
    text = body.decode()
    assert "Hello Universe" in text
    assert "v1.0.0" in text
    assert "docker-01" in text
    assert secret_fingerprint(ENV_SECRET.encode()) in text
    assert ENV_SECRET not in text
    assert FILE_SECRET.decode() not in text


def test_cache_control_no_store_everywhere(run_server):
    for path in ("/", "/healthz", "/info", "/static/styles.css", "/missing"):
        try:
            _, headers, _ = fetch(url_for(run_server, path))
        except HTTPError as error:
            headers = dict(error.headers)
        assert headers["Cache-Control"] == "no-store", path


def test_unknown_path_is_404(run_server):
    try:
        fetch(url_for(run_server, "/nope"))
        raise AssertionError("expected 404")
    except HTTPError as error:
        assert error.code == 404
