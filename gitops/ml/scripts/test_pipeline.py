"""Unit tests for the gate, the registry and the download check."""

import hashlib
import tempfile
import unittest
from pathlib import Path

from fetch import fetch, prepare
from gate import failures
from registry import champion, register


def result(accuracy, auc, champion=(0.97, 0.99)):
    """Return an evaluation result with only the gate metrics."""
    return {
        "candidate": {"accuracy": accuracy, "roc_auc": auc},
        "champion": {"accuracy": champion[0], "roc_auc": champion[1]},
    }


class PipelineTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)

    def test_gate(self):
        self.assertEqual(failures(result(0.96, 0.985), 0.95, 0.98, 0.02), [])
        self.assertEqual(len(failures(result(0.94, 0.99), 0.95, 0.98, 0.05)), 1)
        self.assertEqual(len(failures(result(0.95, 0.99, (0.99, 0.99)), 0.9, 0.9, 0.02)), 1)
        self.assertEqual(len(failures(result(float("nan"), 0.99), 0.95, 0.98, 0.02)), 2)

    def test_register_moves_the_champion(self):
        run, registry = self.dir / "run", self.dir / "registry"
        run.mkdir()
        self.assertEqual(champion(registry, Path("image.pt")), ("released", Path("image.pt")))
        (run / "candidate.pt").write_bytes(b"weights")
        (run / "candidate.json").write_text('{"sha256": "abc"}')
        (run / "evaluation.json").write_text("{}")
        for version in ("v1", "v2", "v3", "v4"):
            register(run, registry, version)
        self.assertEqual(champion(registry), ("v4", registry / "v4" / "model.pt"))
        self.assertEqual((registry / "v4" / "model.pt").read_bytes(), b"weights")
        self.assertEqual({path.name for path in registry.glob("v*")}, {"v2", "v3", "v4"})

    def test_prepare_deletes_old_runs(self):
        old, new = self.dir / "runs" / "old", self.dir / "runs" / "new"
        old.mkdir(parents=True)
        prepare(new)
        self.assertFalse(old.exists())
        self.assertTrue((new / "gate.py").is_file())

    def test_fetch_rejects_a_wrong_hash(self):
        source, target = self.dir / "source", self.dir / "out" / "file"
        source.write_bytes(b"data")
        with self.assertRaises(ValueError):
            fetch(source.as_uri(), "0" * 64, target)
        self.assertEqual(list(target.parent.iterdir()), [])
        fetch(source.as_uri(), hashlib.sha256(b"data").hexdigest(), target)
        self.assertEqual(target.read_bytes(), b"data")


if __name__ == "__main__":
    unittest.main()
