"""Find the champion model and register a new one."""

import json
import shutil
import sys
from pathlib import Path

# The model in the serving image is the champion until the first run passes the gate
RELEASED = Path("/app/models/sidtd_resnet18.pt")
# Each version uses 45 MB of the root disk
KEEP_VERSIONS = 3


def champion(registry: Path, released: Path = RELEASED) -> tuple[str, Path]:
    """Return the version and the weights of the champion."""
    pointer = registry / "champion.json"
    if not pointer.is_file():
        return "released", released
    version = json.loads(pointer.read_text())["version"]
    return version, registry / version / "model.pt"


def register(run: Path, registry: Path, version: str) -> None:
    """Write the version first and the champion pointer last."""
    target = registry / version
    target.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(run / "candidate.pt", target / "model.pt")
    shutil.copyfile(run / "candidate.json", target / "training.json")
    shutil.copyfile(run / "evaluation.json", target / "evaluation.json")
    pointer = {
        "version": version,
        "sha256": json.loads((run / "candidate.json").read_text())["sha256"],
    }
    partial = registry / "champion.json.partial"
    partial.write_text(json.dumps(pointer, indent=2) + "\n")
    partial.replace(registry / "champion.json")
    print(f"champion: {version}")
    versions = sorted(registry.glob("*/model.pt"), key=lambda path: path.stat().st_mtime_ns)
    for old in versions[:-KEEP_VERSIONS]:
        shutil.rmtree(old.parent)


if __name__ == "__main__":
    register(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
