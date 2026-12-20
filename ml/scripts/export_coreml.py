#!/usr/bin/env python3
"""Export steps for CigarBandEmbedding + reference gallery.

Create ML (macOS) does not emit a pure embedding model from the Image Classifier
UI alone. This script:

1. Documents / verifies the Create ML → .mlmodel hand-off
2. Builds a gallery JSON skeleton from labels.resolved.csv for the iOS app
3. Optionally copies a trained .mlmodel into Humidor/Resources/Models/

After you train in Create ML:
  - Save the model as CigarBandEmbedding.mlmodel
  - Prefer exporting the feature extractor / intermediate features if available
  - Or keep the classifier and still ship a gallery of Vision FeaturePrint
    vectors generated on-device (see HumidorCore VisualFingerprintService)

Usage:
  python3 ml/scripts/export_coreml.py
  python3 ml/scripts/export_coreml.py --model ~/Desktop/CigarBandEmbedding.mlmodel
"""

from __future__ import annotations

import argparse
import csv
import json
import shutil
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent
BANDS = ROOT / "datasets" / "bands"
RESOLVED = BANDS / "labels.resolved.csv"
EXPORTS = BANDS / "exports"
GALLERY_OUT = REPO / "Humidor" / "Resources" / "Models" / "CigarBandGallery.json"
MODEL_OUT = REPO / "Humidor" / "Resources" / "Models" / "CigarBandEmbedding.mlmodel"


def stable_cigar_id(brand: str, line: str, vitola: str) -> str:
    import hashlib
    import uuid

    key = f"humidor.catalog.{brand.strip().lower()}|{line.strip().lower()}|{vitola.strip().lower()}"
    digest = hashlib.md5(key.encode("utf-8")).digest()
    b = bytearray(digest)
    b[6] = (b[6] & 0x0F) | 0x30
    b[8] = (b[8] & 0x3F) | 0x80
    return str(uuid.UUID(bytes=bytes(b)))


def build_gallery_manifest() -> dict:
    by_id: dict[str, dict] = {}
    counts: dict[str, int] = defaultdict(int)

    if RESOLVED.exists():
        with RESOLVED.open(newline="") as f:
            for row in csv.DictReader(f):
                cid = row["catalog_id"]
                counts[cid] += 1
                by_id[cid] = {
                    "cigarId": cid,
                    "brand": row["brand"],
                    "line": row["line"],
                    "vitola": row["vitola"],
                    "imageCount": counts[cid],
                    "embeddings": [],
                }
    else:
        print(
            "No labels.resolved.csv yet — writing gallery from catalog_seed.json. "
            "Run prepare_dataset.py after adding photos.",
            file=sys.stderr,
        )
        catalog_path = ROOT / "catalog_seed.json"
        with catalog_path.open() as f:
            for row in json.load(f):
                cid = stable_cigar_id(row["brand"], row["line"], row["vitola"])
                by_id[cid] = {
                    "cigarId": cid,
                    "brand": row["brand"],
                    "line": row["line"],
                    "vitola": row["vitola"],
                    "imageCount": 0,
                    "embeddings": [],
                }

    return {
        "version": 1,
        "modelName": "CigarBandEmbedding",
        "embeddingDim": 0,
        "note": (
            "Class labels from Create ML map to these catalog IDs. "
            "Fill embeddings after an embedding-model export; classifier path uses labels."
        ),
        "entries": list(by_id.values()),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--model",
        type=Path,
        help="Path to trained CigarBandEmbedding.mlmodel to copy into the app bundle",
    )
    args = parser.parse_args()

    EXPORTS.mkdir(parents=True, exist_ok=True)
    gallery = build_gallery_manifest()
    export_path = EXPORTS / "CigarBandGallery.json"
    export_path.write_text(json.dumps(gallery, indent=2) + "\n")
    GALLERY_OUT.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(export_path, GALLERY_OUT)
    print(f"Wrote gallery manifest → {GALLERY_OUT.relative_to(REPO)}")
    print(f"  {len(gallery['entries'])} catalog SKUs from labeled set")

    if args.model:
        if not args.model.exists():
            print(f"Model not found: {args.model}", file=sys.stderr)
            return 1
        shutil.copy2(args.model, MODEL_OUT)
        print(f"Copied model → {MODEL_OUT.relative_to(REPO)}")
    else:
        print(
            "\nCreate ML steps:\n"
            "  1. Open Create ML → New Document → Image Classification\n"
            "  2. Training Data = ml/datasets/bands/createml/\n"
            "  3. Train, then File → Export Model as CigarBandEmbedding.mlmodel\n"
            "  4. Re-run: python3 ml/scripts/export_coreml.py --model /path/to/CigarBandEmbedding.mlmodel\n"
            "\n"
            "Until a custom .mlmodel is bundled, the iOS app uses OCR + catalog\n"
            "search (with gallery metadata ready for class-label mapping)."
        )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
