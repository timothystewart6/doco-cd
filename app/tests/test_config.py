import hashlib

from conftest import ENV_SECRET, FILE_SECRET

from server import resolve_secret_bytes, secret_fingerprint


def expected_fingerprint(raw: bytes) -> str:
    return "sha256:" + hashlib.sha256(raw).hexdigest()[:12]


def test_fingerprint_from_env():
    raw = resolve_secret_bytes(ENV_SECRET, None)
    assert raw == ENV_SECRET.encode()
    assert secret_fingerprint(raw) == expected_fingerprint(ENV_SECRET.encode())


def test_fingerprint_from_file(secret_file):
    raw = resolve_secret_bytes(None, secret_file)
    assert raw == FILE_SECRET
    assert secret_fingerprint(raw) == expected_fingerprint(FILE_SECRET)


def test_env_wins_over_file(secret_file):
    raw = resolve_secret_bytes(ENV_SECRET, secret_file)
    assert raw == ENV_SECRET.encode()
    assert secret_fingerprint(raw) == expected_fingerprint(ENV_SECRET.encode())


def test_empty_env_string_treated_as_unset(secret_file):
    raw = resolve_secret_bytes("", secret_file)
    assert raw == FILE_SECRET


def test_empty_env_and_empty_file_is_unset(tmp_path):
    empty = tmp_path / "empty_secret"
    empty.write_bytes(b"")
    assert resolve_secret_bytes("", str(empty)) is None
    assert secret_fingerprint(None) is None


def test_missing_file_is_unset(tmp_path):
    assert resolve_secret_bytes(None, str(tmp_path / "nope")) is None


def test_fingerprint_shape():
    fp = secret_fingerprint(b"anything")
    assert fp.startswith("sha256:")
    assert len(fp) == len("sha256:") + 12
    int(fp.split(":")[1], 16)  # valid hex
