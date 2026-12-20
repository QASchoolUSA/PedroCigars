#!/usr/bin/env python3
"""Validate band labels and export Create ML folder layout + resolved labels.csv.

Accepts either:
  - labels.csv with columns: image_path,catalog_id,brand,line,vitola
  - folder-per-SKU under images/ like Padron_1964_Anniversary_Diplomatico/*.jpg

Usage:
  python3 ml/scripts/prepare_dataset.py
  python3 ml/scripts/prepare_dataset.py --min-per-class 20
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import re
import shutil
import sys
import uuid
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BANDS = ROOT / "datasets" / "bands"
IMAGES = BANDS / "images"
LABELS = BANDS / "labels.csv"
CATALOG = ROOT / "catalog_seed.json"
OUT_CREATEML = BANDS / "createml"
OUT_LABELS = BANDS / "labels.resolved.csv"
IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".heic", ".webp"}


def stable_cigar_id(brand: str, line: str, vitola: str) -> str:
    """Match HumidorCore StableUUID.cigarID (MD5 UUID v3-style)."""
    key = f"humidor.catalog.{brand.strip().lower()}|{line.strip().lower()}|{vitola.strip().lower()}"
    digest = hashlib.md5(key.encode("utf-8")).digest()
    b = bytearray(digest)
    b[6] = (b[6] & 0x0F) | 0x30
    b[8] = (b[8] & 0x3F) | 0x80
    return str(uuid.UUID(bytes=bytes(b)))


def slug(brand: str, line: str, vitola: str) -> str:
    import unicodedata

    raw = f"{brand}_{line}_{vitola}"
    raw = unicodedata.normalize("NFKD", raw)
    raw = raw.encode("ascii", "ignore").decode("ascii")
    return re.sub(r"[^A-Za-z0-9]+", "_", raw).strip("_")


def load_catalog() -> list[dict]:
    with CATALOG.open() as f:
        return json.load(f)


def catalog_index(rows: list[dict]) -> dict[tuple[str, str, str], dict]:
    index = {}
    for row in rows:
        key = (row["brand"].lower(), row["line"].lower(), row["vitola"].lower())
        row = dict(row)
        row["catalog_id"] = stable_cigar_id(row["brand"], row["line"], row["vitola"])
        index[key] = row
    return index


def parse_folder_name(name: str) -> tuple[str, str, str] | None:
    """Best-effort Brand_Line_Vitola from folder name."""
    parts = [p for p in name.split("_") if p]
    if len(parts) < 3:
        return None
    # Heuristic: last token(s) are vitola when catalog match fails — caller remaps.
    return parts[0], " ".join(parts[1:-1]), parts[-1]


def collect_from_csv(index: dict) -> list[dict]:
    if not LABELS.exists():
        return []
    rows = []
    with LABELS.open(newline="") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames is None:
            return []
        for row in reader:
            brand = (row.get("brand") or "").strip()
            line = (row.get("line") or "").strip()
            vitola = (row.get("vitola") or "").strip()
            path = (row.get("image_path") or "").strip()
            if not path or not brand or not line:
                continue
            if not vitola:
                vitola = "Unknown"
            key = (brand.lower(), line.lower(), vitola.lower())
            match = index.get(key)
            catalog_id = (row.get("catalog_id") or "").strip()
            if match:
                catalog_id = match["catalog_id"]
                brand, line, vitola = match["brand"], match["line"], match["vitola"]
            elif not catalog_id:
                catalog_id = stable_cigar_id(brand, line, vitola)
            image = (BANDS / path).resolve() if not Path(path).is_absolute() else Path(path)
            if not image.exists():
                print(f"WARN missing image: {path}", file=sys.stderr)
                continue
            try:
                rel = str(image.relative_to(BANDS))
            except ValueError:
                rel = str(image)
            rows.append(
                {
                    "image_path": rel,
                    "abs_path": image,
                    "catalog_id": catalog_id,
                    "brand": brand,
                    "line": line,
                    "vitola": vitola,
                    "in_seed_catalog": match is not None,
                }
            )
    return rows


def collect_from_folders(index: dict) -> list[dict]:
    if not IMAGES.exists():
        return []
    rows = []
    for folder in sorted(p for p in IMAGES.iterdir() if p.is_dir()):
        # Try exact catalog match by slug
        matched = None
        for meta in index.values():
            if slug(meta["brand"], meta["line"], meta["vitola"]).lower() == folder.name.lower():
                matched = meta
                break
        if matched is None:
            parsed = parse_folder_name(folder.name)
            if parsed is None:
                print(f"WARN skip folder (cannot parse): {folder.name}", file=sys.stderr)
                continue
            brand, line, vitola = parsed
            key = (brand.lower(), line.lower(), vitola.lower())
            matched = index.get(key)
            if matched is None:
                print(f"WARN unknown SKU folder (not in seed catalog): {folder.name}", file=sys.stderr)
                catalog_id = stable_cigar_id(brand, line, vitola)
                meta = {"brand": brand, "line": line, "vitola": vitola, "catalog_id": catalog_id}
                in_seed = False
            else:
                meta = matched
                in_seed = True
        else:
            meta = matched
            in_seed = True

        for image in sorted(folder.iterdir()):
            if image.suffix.lower() not in IMAGE_EXTS:
                continue
            rows.append(
                {
                    "image_path": str(image.relative_to(BANDS)),
                    "abs_path": image,
                    "catalog_id": meta["catalog_id"],
                    "brand": meta["brand"],
                    "line": meta["line"],
                    "vitola": meta["vitola"],
                    "in_seed_catalog": in_seed,
                }
            )
    return rows


def write_outputs(rows: list[dict], min_per_class: int) -> int:
    if not rows:
        print("No labeled images found. Add photos under ml/datasets/bands/images/ or fill labels.csv")
        return 1

    counts: dict[str, int] = defaultdict(int)
    for row in rows:
        counts[row["catalog_id"]] += 1

    thin = {cid: n for cid, n in counts.items() if n < min_per_class}
    if thin:
        print(f"WARN {len(thin)} classes below --min-per-class={min_per_class}:")
        for cid, n in sorted(thin.items(), key=lambda x: x[1]):
            sample = next(r for r in rows if r["catalog_id"] == cid)
            print(f"  {n:3d}  {sample['brand']} {sample['line']} ({sample['vitola']})")

    unknown = [r for r in rows if not r["in_seed_catalog"]]
    if unknown:
        skus = sorted({(r["brand"], r["line"], r["vitola"]) for r in unknown})
        print(f"WARN {len(skus)} SKUs not in seed catalog — add them to CatalogService / catalog_seed.json:")
        for brand, line, vitola in skus:
            print(f"  - {brand} / {line} / {vitola}")

    OUT_LABELS.parent.mkdir(parents=True, exist_ok=True)
    with OUT_LABELS.open("w", newline="") as f:
        writer = csv.DictWriter(
            f, fieldnames=["image_path", "catalog_id", "brand", "line", "vitola", "in_seed_catalog"]
        )
        writer.writeheader()
        for row in rows:
            writer.writerow(
                {
                    "image_path": row["image_path"],
                    "catalog_id": row["catalog_id"],
                    "brand": row["brand"],
                    "line": row["line"],
                    "vitola": row["vitola"],
                    "in_seed_catalog": row["in_seed_catalog"],
                }
            )

    if OUT_CREATEML.exists():
        shutil.rmtree(OUT_CREATEML)
    OUT_CREATEML.mkdir(parents=True)

    for row in rows:
        class_dir = OUT_CREATEML / slug(row["brand"], row["line"], row["vitola"])
        class_dir.mkdir(parents=True, exist_ok=True)
        dest = class_dir / row["abs_path"].name
        if not dest.exists():
            shutil.copy2(row["abs_path"], dest)

    print(f"Wrote {OUT_LABELS.relative_to(ROOT.parent)}")
    print(f"Wrote Create ML folders → {OUT_CREATEML.relative_to(ROOT.parent)}")
    print(f"{len(rows)} images across {len(counts)} classes")
    print("Next: open Create ML, train Image Classifier on createml/, then run export_coreml.py")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--min-per-class", type=int, default=20)
    args = parser.parse_args()

    index = catalog_index(load_catalog())
    rows = collect_from_csv(index)
    if not rows:
        rows = collect_from_folders(index)
    else:
        # Merge folder layout if both present
        folder_rows = collect_from_folders(index)
        seen = {r["abs_path"] for r in rows}
        for row in folder_rows:
            if row["abs_path"] not in seen:
                rows.append(row)

    return write_outputs(rows, args.min_per_class)


if __name__ == "__main__":
    raise SystemExit(main())
