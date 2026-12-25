"""Fine-tune the champion on the SIDTD train split."""

import argparse
import hashlib
import json
import time
import zipfile
from pathlib import Path

import torch
from infer_kit.config import ModelConfig
from infer_kit.model import NORMALIZE, resize_transform
from registry import champion
from torch import nn
from torchvision import models
from torchvision.transforms import v2
from train_sidtd import LABELS, evaluate, list_samples, load_tensors, split_by_source

IMAGE_SIZE = 384
# The seed of the released model, so its train images never become test images
SPLIT_SEED = 0
# Small batches keep the memory below the pod limit
BATCH_SIZE = 8
CPU = torch.device("cpu")
RESIZE = resize_transform(ModelConfig(name="resnet18", image_size=IMAGE_SIZE))


def load_model(path: Path) -> nn.Module:
    """Load ResNet18 weights with the 2 output labels."""
    model = models.resnet18(weights=None)
    model.fc = nn.Linear(model.fc.in_features, len(LABELS))
    model.load_state_dict(torch.load(path, map_location="cpu", weights_only=True))
    return model


def load_split(zip_path: Path, split: str) -> tuple[torch.Tensor, torch.Tensor]:
    """Return the images and labels of one split."""
    with zipfile.ZipFile(zip_path) as zf:
        return load_tensors(zf, split_by_source(list_samples(zf), SPLIT_SEED)[split], RESIZE)


def main() -> None:
    """Train, then write the last weights and a report with the validation metrics."""
    parser = argparse.ArgumentParser()
    parser.add_argument("--zip", type=Path, required=True)
    parser.add_argument("--registry", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--epochs", type=int, required=True)
    parser.add_argument("--lr", type=float, required=True)
    args = parser.parse_args()
    if args.epochs < 1:
        parser.error("--epochs must be at least 1")

    torch.manual_seed(0)
    parent, weights = champion(args.registry)
    model = load_model(weights)
    augment = v2.Compose([v2.ColorJitter(0.2, 0.2, 0.2), v2.RandomAffine(degrees=3)])
    optimizer = torch.optim.AdamW(model.parameters(), lr=args.lr, weight_decay=1e-4)
    loss_fn = nn.CrossEntropyLoss()
    with zipfile.ZipFile(args.zip) as zf:
        samples = split_by_source(list_samples(zf), SPLIT_SEED)["train"]
        print(f"fine-tune {parent} on {len(samples)} images", flush=True)
        for epoch in range(1, args.epochs + 1):
            model.train()
            start, total = time.perf_counter(), 0.0
            for step, idx in enumerate(torch.randperm(len(samples)).split(BATCH_SIZE), 1):
                # Decoded for each batch, because the full split needs 1.6 GB
                images, labels = load_tensors(zf, [samples[i] for i in idx], RESIZE)
                batch = NORMALIZE(torch.stack([augment(image) for image in images]))
                loss = loss_fn(model(batch), labels)
                optimizer.zero_grad()
                loss.backward()
                optimizer.step()
                total += loss.item() * len(idx)
                if step % 50 == 0:
                    seconds = time.perf_counter() - start
                    print(f"epoch {epoch} step {step}: {seconds:.0f}s", flush=True)
            print(f"epoch {epoch}: loss {total / len(samples):.4f}", flush=True)

    val = evaluate(model, *load_split(args.zip, "val"), NORMALIZE, CPU, BATCH_SIZE)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    torch.save(model.state_dict(), args.out)
    report = {
        "parent": parent,
        "epochs": args.epochs,
        "learning_rate": args.lr,
        "val": val,
        "sha256": hashlib.sha256(args.out.read_bytes()).hexdigest(),
    }
    args.out.with_suffix(".json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
