"""Score the candidate and the champion on the same test split."""

import argparse
import json
from pathlib import Path

from infer_kit.model import NORMALIZE
from registry import champion
from train import BATCH_SIZE, CPU, load_model, load_split
from train_sidtd import evaluate


def main() -> None:
    """Write the metrics of both models to one JSON file."""
    parser = argparse.ArgumentParser()
    parser.add_argument("--zip", type=Path, required=True)
    parser.add_argument("--registry", type=Path, required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()

    version, weights = champion(args.registry)
    images, labels = load_split(args.zip, "test")
    result = {"champion_version": version, "test_images": len(labels)}
    for name, path in (("candidate", args.candidate), ("champion", weights)):
        result[name] = evaluate(load_model(path), images, labels, NORMALIZE, CPU, BATCH_SIZE)
    args.out.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
