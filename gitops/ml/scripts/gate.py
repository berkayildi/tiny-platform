"""Pass only a candidate that is good enough and not worse than the champion."""

import argparse
import json
import sys
from pathlib import Path


def failures(result: dict, min_accuracy: float, min_auc: float, max_drop: float) -> list[str]:
    """Return one line for each failed check."""
    candidate, champion = result["candidate"], result["champion"]
    checks = [
        ("accuracy", min_accuracy, "the minimum"),
        ("roc_auc", min_auc, "the minimum"),
        ("accuracy", champion["accuracy"] - max_drop, "the champion limit"),
        ("roc_auc", champion["roc_auc"] - max_drop, "the champion limit"),
    ]
    # Written as "not >=", so a NaN metric fails
    return [
        f"{metric} {candidate[metric]:.4f} is below {name} {limit:.4f}"
        for metric, limit, name in checks
        if not candidate[metric] >= limit
    ]


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("evaluation", type=Path)
    parser.add_argument("--min-accuracy", type=float, required=True)
    parser.add_argument("--min-auc", type=float, required=True)
    parser.add_argument("--max-drop", type=float, required=True)
    args = parser.parse_args()
    failed = failures(
        json.loads(args.evaluation.read_text()), args.min_accuracy, args.min_auc, args.max_drop
    )
    print("\n".join(failed) or "gate passed")
    sys.exit(1 if failed else 0)
