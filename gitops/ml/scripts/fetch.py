"""Prepare the run directory, then download each input once and check its sha256."""

import hashlib
import shutil
import ssl
import sys
import urllib.request
from pathlib import Path


def sha256(path: Path) -> str:
    """Return the sha256 of a file without a full read into memory."""
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def prepare(run: Path) -> None:
    """Delete old runs and copy the scripts, so a git change does not reach a started run."""
    shutil.rmtree(run.parent, ignore_errors=True)
    run.mkdir(parents=True)
    for script in Path(__file__).parent.glob("*.py"):
        shutil.copyfile(script, run / script.name)


def tls_context() -> ssl.SSLContext:
    """Trust the system CAs and the intermediate that the dataset server does not send."""
    context = ssl.create_default_context()
    context.load_verify_locations(Path(__file__).with_name("geant-tls-rsa-1.pem"))
    return context


def fetch(url: str, digest: str, path: Path) -> None:
    """Download to a partial file and move it only after the hash check."""
    if path.is_file() and sha256(path) == digest:
        print(f"{path} is cached", flush=True)
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    partial = path.with_name(f"{path.name}.partial")
    print(f"download {url}", flush=True)
    try:
        with (
            urllib.request.urlopen(url, timeout=60, context=tls_context()) as response,
            partial.open("wb") as f,
        ):
            while chunk := response.read(1 << 20):
                f.write(chunk)
        if (actual := sha256(partial)) != digest:
            raise ValueError(f"sha256 mismatch for {url}: {actual}")
        partial.replace(path)
    finally:
        partial.unlink(missing_ok=True)


if __name__ == "__main__":
    prepare(Path(sys.argv[1]))
    args = sys.argv[2:]
    for url, digest, path in zip(args[::3], args[1::3], args[2::3], strict=True):
        fetch(url, digest, Path(path))
