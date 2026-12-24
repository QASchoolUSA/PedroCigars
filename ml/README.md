# Cigar band detection — training

On-device ID combines **Vision OCR** + **band visual embeddings** matched against a reference gallery. The app looks for `CigarBandEmbedding.mlmodel` in `Humidor/Resources/Models/`.

## What you provide

| Item | Target |
|------|--------|
| Band-focused photos (preferred) | Clear cigar ring / band |
| Labels | Brand + line (+ vitola) |
| Volume | ≥20–30 images per SKU for first 15–30 cigars |
| Variety | Angles, lighting, partial bands, box vs loose |

Photos stay local (gitignored under `datasets/bands/images/`).

## Fetch quality band photos (Decodo, multi-source)

Training images must pass a **KEEP** quality gate (real stick, enough resolution, band-friendly filename scoring). Weak files go to `datasets/bands/quarantine/`.

Sources (vary lighting/angles): **halfwheel**, **Neptune Cigar**, **Atlantic Cigar**.  
Popularity tiers: `ml/popularity_tiers.json` (`S` must-know → `A` common → `B/C` later).  
API key: project-root `.decodo.env` (`API_KEY=…`).

```bash
# Re-score existing pulls; quarantine rejects
python3 ml/scripts/fetch_band_images.py --qa-only

# Tier S popular lines — multi-source, 8 KEEP each
python3 ml/scripts/fetch_band_images.py --tier S --per-cigar 8 --sources halfwheel,neptune,atlantic

# Deepen one brand
python3 ml/scripts/fetch_band_images.py --brand Cohiba --per-cigar 25

# Coverage vs tier targets
python3 ml/scripts/coverage_report.py
```

Only KEEP rows are written to `labels.csv` (columns include `source`, `qa_score`). Prefer your own phone band photos to close the domain gap before shipping the Core ML model.

## Label formats

**CSV** — edit `datasets/bands/labels.csv`:

```csv
image_path,catalog_id,brand,line,vitola
images/padron_01.jpg,,Padron,1964 Anniversary,Diplomatico
```

Leave `catalog_id` blank; `prepare_dataset.py` fills stable IDs matching the iOS catalog.

**Folders** — or organize:

```
datasets/bands/images/
  Padron_1964_Anniversary_Diplomatico/
    shot01.jpg
    shot02.jpg
```

Folder names should match `Brand_Line_Vitola` slugs from the seed catalog (`ml/catalog_seed.json`).

## Train

```bash
# 1. Validate labels + export Create ML folders
python3 ml/scripts/prepare_dataset.py

# 2. Open Create ML (Xcode → Open Developer Tool → Create ML)
#    New Document → Image Classification
#    Training Data: ml/datasets/bands/createml/
#    Train, then Export as CigarBandEmbedding.mlmodel

# 3. Install model + gallery into the app bundle
python3 ml/scripts/export_coreml.py --model ~/Desktop/CigarBandEmbedding.mlmodel
```

Rebuild the iOS app. Profile → visual ID status should read **Core ML band embedding loaded**.

## How inference works

1. User photographs the band.
2. OCR extracts text → catalog fuzzy match.
3. Visual path embeds the image (custom Core ML model if bundled; otherwise Vision FeaturePrint).
4. Cosine / distance match against gallery entries → candidates merged with OCR.
5. User **always confirms** before the stick is placed in a humidor.

## Expanding the catalog

Unknown brand/line/vitola pairs are reported by `prepare_dataset.py`. Add them to:

1. `HumidorCore/Services/CatalogService.swift` seed rows
2. `ml/catalog_seed.json`

IDs are deterministic from `brand|line|vitola` via `StableUUID.cigarID`.

## CHC pairing names

`ml/scripts/build_chc_identity.py` maps every cigar named in the CHC humidor seeds and pairing archive onto the local catalog. The app loads `Humidor/Resources/Seed/chc_cigar_identity.json` so catalog search and band OCR can resolve those names, including accented spellings such as `Padrón`.

The bundled `CigarBandEmbedding.mlmodel` still classifies only the original photographed SKUs. Band photos for the new CHC names are not in the repo (`ml/datasets/bands/images/` is gitignored and empty here), so the visual classifier was not retrained. After band photos exist, fetch or add them, retrain, and export again.
