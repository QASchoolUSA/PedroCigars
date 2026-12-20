#!/usr/bin/env python3
"""Report band-image coverage vs popularity tiers and KEEP targets."""

from __future__ import annotations

import csv
import json
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BANDS = ROOT / "datasets" / "bands"
LABELS = BANDS / "labels.csv"
CATALOG = ROOT / "catalog_seed.json"
TIERS = ROOT / "popularity_tiers.json"


def main() -> None:
    catalog = json.loads(CATALOG.read_text())
    tiers_doc = json.loads(TIERS.read_text())
    targets = tiers_doc.get("targets", {})

    # brand|line -> tier
    line_tier: dict[tuple[str, str], str] = {}
    for tier_name, items in tiers_doc.get("tiers", {}).items():
        for item in items:
            line_tier[(item["brand"].lower(), item["line"].lower())] = tier_name

    counts: dict[tuple[str, str, str], dict] = defaultdict(
        lambda: {"n": 0, "sources": set()}
    )
    if LABELS.exists():
        with LABELS.open(newline="") as f:
            for row in csv.DictReader(f):
                key = (row["brand"], row["line"], row["vitola"])
                counts[key]["n"] += 1
                src = row.get("source") or "unknown"
                counts[key]["sources"].add(src)

    print("Band image coverage\n" + "=" * 72)
    by_tier: dict[str, list] = defaultdict(list)
    for row in catalog:
        key = (row["brand"], row["line"], row["vitola"])
        tier = row.get("tier") or line_tier.get(
            (row["brand"].lower(), row["line"].lower()), "?"
        )
        info = counts.get(key, {"n": 0, "sources": set()})
        min_keep = targets.get(tier, {}).get("min_keep", 20)
        sources_min = targets.get(tier, {}).get("sources_min", 1)
        n = info["n"]
        nsrc = len(info["sources"])
        status = "OK" if n >= min_keep and nsrc >= sources_min else (
            "THIN" if n > 0 else "EMPTY"
        )
        by_tier[tier].append((status, n, nsrc, min_keep, sources_min, key))

    total_ok = total_thin = total_empty = 0
    for tier in ("S", "A", "B", "C", "?"):
        rows = by_tier.get(tier, [])
        if not rows:
            continue
        print(f"\nTier {tier}  (target ≥{targets.get(tier, {}).get('min_keep', '?')} KEEP, "
              f"≥{targets.get(tier, {}).get('sources_min', '?')} sources)")
        for status, n, nsrc, min_keep, sources_min, key in sorted(
            rows, key=lambda x: (x[0] != "OK", x[1], x[5])
        ):
            brand, line, vitola = key
            flag = {"OK": "✓", "THIN": "·", "EMPTY": "✗"}[status]
            print(
                f"  {flag} {status:5} {n:3d}/{min_keep} imgs  {nsrc}/{sources_min} src  "
                f"{brand} | {line} | {vitola}"
            )
            if status == "OK":
                total_ok += 1
            elif status == "THIN":
                total_thin += 1
            else:
                total_empty += 1

    print("\n" + "=" * 72)
    print(f"OK={total_ok}  THIN={total_thin}  EMPTY={total_empty}")
    print("Fill gaps: python3 ml/scripts/fetch_band_images.py --tier S --per-cigar 25")


if __name__ == "__main__":
    main()
