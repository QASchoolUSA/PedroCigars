#!/usr/bin/env python3
"""Fetch quality cigar-band photos via Decodo into datasets/bands/.

Sources: halfwheel, neptune, atlantic (multi-source for lighting/angle variety).
Only KEEP images (band-forward QA) are written to labels.csv.
Weak files go to datasets/bands/quarantine/.

Credentials: project-root .decodo.env with API_KEY=...

Examples:
  python3 ml/scripts/fetch_band_images.py --tier S --per-cigar 8 --sources halfwheel,neptune,atlantic
  python3 ml/scripts/fetch_band_images.py --brand Cohiba --line Behike --per-cigar 10
  python3 ml/scripts/fetch_band_images.py --qa-only   # re-score existing images
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any
from urllib.parse import quote_plus, urljoin, urlparse

# Local QA helpers
sys.path.insert(0, str(Path(__file__).resolve().parent))
from band_image_qa import evaluate_image  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent
BANDS = ROOT / "datasets" / "bands"
IMAGES = BANDS / "images"
QUARANTINE = BANDS / "quarantine"
LABELS = BANDS / "labels.csv"
META = BANDS / "fetch_meta.jsonl"
CATALOG = ROOT / "catalog_seed.json"
TIERS = ROOT / "popularity_tiers.json"
ENV_FILE = REPO / ".decodo.env"

DECODO_SCRAPE = "https://data.decodo.com/v1/scrape"
DECODO_SEARCH = "https://data.decodo.com/v1/search"

UA = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
)

SOURCES = ("halfwheel", "neptune", "atlantic")

SKIP_NAME_RE = re.compile(
    r"(logo|headshot|avatar|icon|sprite|adserve|adfyre|onesignal|"
    r"favicon|badge|banner|button|pixel|tracking|emoji|gravatar|"
    r"halfwheelwide|disqus|placeholder|hwinstagram|instagram|"
    r"booth-ipcpr|ipcpr|thumb_|headshot|spacer|pixel)",
    re.I,
)
IMG_EXT_RE = re.compile(r"\.(?:jpe?g|png|webp)(?:\?|$)", re.I)
SIZE_SUFFIX_RE = re.compile(r"-\d{2,4}x\d{2,4}(?=\.(?:jpe?g|png|webp))", re.I)
SRC_ATTR_RE = re.compile(
    r"""(?:src|data-src|data-lazy-src|data-original|data-zoom-image)=["']([^"']+)["']""",
    re.I,
)
ABS_IMG_RE = re.compile(
    r"https?://[^\s\"'<>]+\.(?:jpe?g|png|webp)(?:\?[^\s\"'<>]*)?",
    re.I,
)


def load_api_key() -> str:
    key = os.environ.get("DECODO_API_KEY") or os.environ.get("API_KEY")
    if key:
        return key.strip()
    if ENV_FILE.exists():
        for line in ENV_FILE.read_text().splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k.strip() in {"API_KEY", "DECODO_API_KEY"}:
                return v.strip().strip('"').strip("'")
    raise SystemExit(
        f"Missing Decodo API key. Set API_KEY in {ENV_FILE} or env DECODO_API_KEY."
    )


def slugify(brand: str, line: str, vitola: str) -> str:
    """Match prepare_dataset.slug — ASCII alphanumeric underscores only."""
    import unicodedata

    raw = f"{brand}_{line}_{vitola}"
    raw = unicodedata.normalize("NFKD", raw)
    raw = raw.encode("ascii", "ignore").decode("ascii")
    return re.sub(r"[^A-Za-z0-9]+", "_", raw).strip("_")


def _tokens(text: str) -> list[str]:
    return [t for t in re.split(r"\W+", text.lower()) if len(t) > 1]


def decodo_post(url: str, payload: dict[str, Any], api_key: str, timeout: int = 90) -> dict[str, Any]:
    body = json.dumps(payload).encode("utf-8")
    last_err: Exception | None = None
    for attempt in range(6):
        req = urllib.request.Request(
            url,
            data=body,
            method="POST",
            headers={
                "Accept": "application/json",
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
                "User-Agent": UA,
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            last_err = exc
            if exc.code in {429, 500, 502, 503, 504} and attempt < 5:
                wait = min(60.0, (2 ** attempt) * 1.5)
                print(f"  ! Decodo HTTP {exc.code}; retry in {wait:.0f}s", file=sys.stderr)
                time.sleep(wait)
                continue
            raise
        except (urllib.error.URLError, TimeoutError) as exc:
            last_err = exc
            if attempt < 5:
                wait = min(45.0, (2 ** attempt) * 1.2)
                print(f"  ! Decodo network error; retry in {wait:.0f}s", file=sys.stderr)
                time.sleep(wait)
                continue
            raise
    raise last_err or RuntimeError("decodo_post failed")


def search_site(site: str, query: str, api_key: str, limit: int = 6) -> list[dict[str, Any]]:
    data = decodo_post(
        DECODO_SEARCH,
        {"query": f"site:{site} {query}", "limit": limit},
        api_key,
    )
    return list(data.get("search_results") or [])


def scrape_html(page_url: str, api_key: str) -> str:
    data = decodo_post(
        DECODO_SCRAPE,
        {"url": page_url, "headless": "html", "proxy_pool": "standard"},
        api_key,
        timeout=120,
    )
    results = data.get("results") or [data]
    first = results[0] if isinstance(results, list) else results
    if not isinstance(first, dict):
        return ""
    return first.get("content") or ""


def normalize_image_url(url: str, base: str) -> str | None:
    if not url or url.startswith("data:"):
        return None
    if url.startswith("//"):
        url = "https:" + url
    elif url.startswith("/"):
        url = urljoin(base, url)
    if not url.startswith("http"):
        return None
    # Strip size query params that force tiny thumbs when possible
    parsed = urlparse(url)
    path = parsed.path
    if not IMG_EXT_RE.search(path) and not IMG_EXT_RE.search(url):
        return None
    path = SIZE_SUFFIX_RE.sub("", path)
    # Neptune / BigCommerce often use stencil sizes — prefer original when present
    path = re.sub(r"/stencil/\d+x\d+/", "/stencil/original/", path)
    clean = f"{parsed.scheme}://{parsed.netloc}{path}"
    if "bigcommerce" in parsed.netloc and "c=" not in (parsed.query or ""):
        return clean
    if parsed.query and "bigcommerce" in parsed.netloc:
        return clean + "?c=2"
    return clean


def host_allowed(url: str, source: str) -> bool:
    host = urlparse(url).netloc.lower()
    if source == "halfwheel":
        return "halfwheel.com" in host
    if source == "neptune":
        return "neptune" in host or "cloudinary" in host or "neptunecigar" in host
    if source == "atlantic":
        return "atlantic" in host or "bigcommerce" in host or "cdn11" in host
    return True


def extract_images(html: str, page_url: str, source: str, brand: str, line: str) -> list[str]:
    found: list[str] = []
    seen: set[str] = set()
    brand_tokens = [t for t in _tokens(brand) if len(t) > 2]
    line_tokens = [t for t in _tokens(line) if len(t) > 2]

    def add(raw: str) -> None:
        u = normalize_image_url(raw, page_url)
        if not u or u in seen:
            return
        if SKIP_NAME_RE.search(u) or SKIP_NAME_RE.search(Path(urlparse(u).path).name):
            return
        if not host_allowed(u, source):
            # Still allow CDN product hosts for retailer pages
            if source == "halfwheel" and "wp-content/uploads" not in u:
                return
            if source != "halfwheel" and not any(
                x in u.lower() for x in ("product", "upload", "image", "media", "cdn", "cloudinary")
            ):
                return
        seen.add(u)
        found.append(u)

    for m in SRC_ATTR_RE.finditer(html):
        add(m.group(1))
    for m in ABS_IMG_RE.finditer(html):
        add(m.group(0))

    def rank(url: str) -> tuple[float, str]:
        name = Path(urlparse(url).path).name.lower()
        score = 0.0
        score += sum(2 for t in brand_tokens if t in name)
        score += sum(2 for t in line_tokens if t in name)
        if any(k in name for k in ("band", "closeup", "close-up", "ring")):
            score += 4
        if re.search(r"-\d+\.(?:jpe?g|png|webp)$", name):
            score += 1
        if "box" in name and "band" not in name:
            score -= 3
        if "sampler" in name or "vitola" in name:
            score -= 3
        if source == "halfwheel" and "wp-content/uploads" in url:
            score += 1
        return (-score, name)

    found.sort(key=rank)
    return found


def _brand_slugs(brand: str) -> list[str]:
    compact = re.sub(r"[^a-z0-9]+", "", brand.lower())
    dashed = re.sub(r"[^a-z0-9]+", "-", brand.lower()).strip("-")
    unders = re.sub(r"[^a-z0-9]+", "_", brand.lower()).strip("_")
    parts = [t for t in _tokens(brand) if len(t) > 2]
    out = {compact, dashed, unders, brand.lower().replace(" ", "-"), brand.lower().replace(" ", "")}
    if parts:
        out.add("-".join(parts))
    # Common aliases
    aliases = {
        "arturofuente": ["fuente", "arturo-fuente", "fuente-fuente"],
        "ligaprivada": ["liga-privada", "liga", "drew-estate-liga"],
        "romeoyjulieta": ["romeo-y-julieta", "romeo"],
        "hoyodemonterrey": ["hoyo-de-monterrey", "hoyo"],
        "epcarrillo": ["e-p-carrillo", "ep-carrillo", "carrillo"],
        "ajfernandez": ["aj-fernandez", "a-j-fernandez"],
    }
    for key, vals in aliases.items():
        if key in compact:
            out.update(vals)
    return [x for x in out if x]


def pick_page_url(
    results: list[dict[str, Any]],
    source: str,
    brand: str,
    line: str,
    vitola: str = "",
) -> str | None:
    brand_l = brand.lower()
    brand_slugs = _brand_slugs(brand)
    line_tokens = [t for t in _tokens(line) if len(t) > 2]
    vitola_tokens = [t for t in _tokens(vitola) if len(t) > 2 and t not in {"no", "the"}]
    domain = {
        "halfwheel": "halfwheel.com",
        "neptune": "neptunecigar.com",
        "atlantic": "atlanticcigar.com",
    }[source]
    scored: list[tuple[int, str]] = []
    for row in results:
        link = (row.get("link") or row.get("original_link") or "").rstrip("/")
        if domain not in link:
            continue
        # Prefer English halfwheel over localized mirrors
        host = urlparse(link).netloc.lower()
        if source == "halfwheel" and (
            host.startswith(("es.", "fr.", "de.", "it.", "pt.")) or host.count(".") > 2
        ):
            # allow www.halfwheel.com / halfwheel.com only
            if host not in {"halfwheel.com", "www.halfwheel.com"}:
                continue
        path = urlparse(link).path.lower()
        if path in {"", "/"} or any(
            x in path
            for x in (
                "/tag/",
                "/category/",
                "/collections/",
                "/author/",
                "/cart",
                "/account",
                "/brands/",
                "/brand/",
            )
        ):
            continue
        title = (row.get("title") or "").lower()
        desc = (row.get("description") or "").lower()
        blob = f"{title} {path} {desc}"
        path_compact = re.sub(r"[^a-z0-9]+", "", path)

        brand_in_path = any(s.replace("-", "") in path_compact for s in brand_slugs if len(s) > 3)
        brand_in_title = brand_l in title or any(
            s.replace("-", " ") in title for s in brand_slugs if len(s) > 3
        )
        if not (brand_in_path or brand_in_title):
            continue  # hard require brand signal

        score = 0
        if brand_in_path:
            score += 6
        if brand_in_title:
            score += 4
        score += 2 * sum(1 for t in line_tokens if t in blob)
        # Require at least one line token for retailer product pages
        if source in {"neptune", "atlantic"} and line_tokens:
            if not any(t in path or t in title for t in line_tokens):
                score -= 8
        score += 3 * sum(1 for t in vitola_tokens if t in blob)
        if vitola_tokens and all(t in blob for t in vitola_tokens[:2]):
            score += 3
        line_l = line.lower()
        for sibling in (
            "melanio",
            "gran reserva",
            "edicion limitada",
            "medio siglo",
            "hemingway",
            "don carlos",
            "excalibur",
            "le careme",
            "cabaiguan",
        ):
            if sibling in blob and sibling not in line_l and sibling not in brand_l and sibling not in vitola.lower():
                score -= 6
        if source == "halfwheel" and re.search(r"/\d+$", path):
            score += 2
        if source == "neptune" and ("/cigar/" in path or "/cigars/" in path):
            score += 3
        if source == "atlantic" and path.count("/") >= 1 and ".html" not in path:
            score += 1
        scored.append((score, link))
    if not scored:
        return None
    scored.sort(key=lambda x: (-x[0], x[1]))
    # Minimum confidence: brand matched + some line signal preferred
    best_score, best = scored[0]
    if best_score < 6:
        return None
    return best


def download_bytes(url: str, referer: str, retries: int = 2) -> bytes | None:
    headers = {"User-Agent": UA, "Referer": referer}
    for attempt in range(retries + 1):
        try:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=60) as resp:
                return resp.read()
        except Exception:  # noqa: BLE001
            time.sleep(0.6 * (attempt + 1))
    return None


def load_catalog(
    brand: str | None,
    line: str | None,
    tier: str | None,
) -> list[dict[str, str]]:
    rows = json.loads(CATALOG.read_text())
    tier_pairs: set[tuple[str, str]] | None = None
    if tier:
        tiers_doc = json.loads(TIERS.read_text())
        wanted = []
        for t in tier.upper().split(","):
            wanted.extend(tiers_doc.get("tiers", {}).get(t.strip(), []))
        tier_pairs = {(x["brand"].lower(), x["line"].lower()) for x in wanted}

    out = []
    for row in rows:
        if brand and row["brand"].lower() != brand.lower():
            continue
        if line and row["line"].lower() != line.lower():
            continue
        if tier_pairs is not None:
            if (row["brand"].lower(), row["line"].lower()) not in tier_pairs:
                # Also allow catalog row.tier
                if str(row.get("tier", "")).upper() not in {t.strip() for t in tier.upper().split(",")}:
                    continue
        out.append(row)
    return out


def read_existing_labels() -> list[dict[str, str]]:
    if not LABELS.exists():
        return []
    with LABELS.open(newline="") as f:
        return list(csv.DictReader(f))


LABEL_FIELDS = ["image_path", "catalog_id", "brand", "line", "vitola", "source", "qa_score"]


def write_labels(rows: list[dict[str, str]]) -> None:
    LABELS.parent.mkdir(parents=True, exist_ok=True)
    seen: set[str] = set()
    unique: list[dict[str, str]] = []
    for r in rows:
        p = r.get("image_path", "")
        if not p or p in seen:
            continue
        seen.add(p)
        unique.append({k: r.get(k, "") for k in LABEL_FIELDS})
    with LABELS.open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=LABEL_FIELDS)
        w.writeheader()
        w.writerows(unique)


def append_meta(record: dict[str, Any]) -> None:
    META.parent.mkdir(parents=True, exist_ok=True)
    with META.open("a") as f:
        f.write(json.dumps(record) + "\n")


def already_have_for(slug: str, labels: list[dict[str, str]]) -> int:
    prefix = f"images/{slug}/"
    return sum(1 for r in labels if r.get("image_path", "").startswith(prefix))


def next_index(slug: str, dest_dir: Path) -> int:
    existing = list(dest_dir.glob(f"{slug}_*")) if dest_dir.exists() else []
    nums = []
    for p in existing:
        m = re.search(rf"{re.escape(slug)}_(\d+)", p.stem)
        if m:
            nums.append(int(m.group(1)))
    return (max(nums) + 1) if nums else 1


def quarantine_path(rel_image: str) -> Path:
    return QUARANTINE / Path(rel_image).name


def qa_existing_labels() -> tuple[int, int]:
    """Re-score on-disk images; move rejects to quarantine and rewrite labels."""
    labels = read_existing_labels()
    kept: list[dict[str, str]] = []
    n_keep = n_rej = 0
    for row in labels:
        rel = row.get("image_path", "")
        path = BANDS / rel
        if not path.exists():
            n_rej += 1
            continue
        qa = evaluate_image(
            path.read_bytes(),
            filename=path.name,
            brand=row.get("brand", ""),
            line=row.get("line", ""),
        )
        if qa.keep:
            row["qa_score"] = f"{qa.score:.2f}"
            row.setdefault("source", row.get("source", "legacy"))
            kept.append(row)
            n_keep += 1
        else:
            QUARANTINE.mkdir(parents=True, exist_ok=True)
            dest = quarantine_path(rel)
            try:
                path.replace(dest)
            except Exception:  # noqa: BLE001
                path.unlink(missing_ok=True)
            append_meta(
                {
                    "event": "quarantine",
                    "image_path": rel,
                    "reasons": qa.reasons,
                    "score": qa.score,
                }
            )
            n_rej += 1
            print(f"  quarantine {rel} ({','.join(qa.reasons)} score={qa.score:.2f})")
    write_labels(kept)
    return n_keep, n_rej


def fetch_from_source(
    source: str,
    row: dict[str, str],
    api_key: str,
    need: int,
    sleep_s: float,
    labels: list[dict[str, str]],
    used_urls: set[str],
) -> int:
    brand, line, vitola = row["brand"], row["line"], row["vitola"]
    slug = slugify(brand, line, vitola)
    query = f"{brand} {line} {vitola}"
    site = {
        "halfwheel": "halfwheel.com",
        "neptune": "neptunecigar.com",
        "atlantic": "atlanticcigar.com",
    }[source]

    print(f"  [{source}] search: {query}")
    results = search_site(site, f"{query} cigar", api_key)
    time.sleep(sleep_s)
    page = pick_page_url(results, source, brand, line, vitola)
    if not page:
        results = search_site(site, f"{brand} {line}", api_key)
        time.sleep(sleep_s)
        page = pick_page_url(results, source, brand, line, vitola)
    if not page:
        print(f"  [{source}] no page")
        return 0

    print(f"  [{source}] page: {page}")
    html = scrape_html(page, api_key)
    time.sleep(sleep_s)
    imgs = extract_images(html, page, source, brand, line)
    print(f"  [{source}] candidates: {len(imgs)}")

    dest_dir = IMAGES / slug
    dest_dir.mkdir(parents=True, exist_ok=True)
    idx = next_index(slug, dest_dir)
    saved = 0

    for url in imgs:
        if saved >= need:
            break
        if url in used_urls:
            continue
        data = download_bytes(url, referer=page)
        time.sleep(0.2)
        if not data:
            continue
        qa = evaluate_image(data, filename=urlparse(url).path, brand=brand, line=line)
        if not qa.keep:
            append_meta(
                {
                    "event": "reject",
                    "source": source,
                    "url": url,
                    "reasons": qa.reasons,
                    "score": qa.score,
                    "brand": brand,
                    "line": line,
                }
            )
            continue

        ext = Path(urlparse(url).path).suffix.lower() or ".jpg"
        if ext not in {".jpg", ".jpeg", ".png", ".webp"}:
            ext = ".jpg"
        name = f"{slug}_{idx:02d}_{source}{ext}"
        dest = dest_dir / name
        while dest.exists():
            idx += 1
            name = f"{slug}_{idx:02d}_{source}{ext}"
            dest = dest_dir / name
        dest.write_bytes(data)
        rel = f"images/{slug}/{name}"
        labels.append(
            {
                "image_path": rel,
                "catalog_id": "",
                "brand": brand,
                "line": line,
                "vitola": vitola,
                "source": source,
                "qa_score": f"{qa.score:.2f}",
            }
        )
        append_meta(
            {
                "event": "keep",
                "source": source,
                "url": url,
                "page": page,
                "image_path": rel,
                "score": qa.score,
                "width": qa.width,
                "height": qa.height,
                "brand": brand,
                "line": line,
                "vitola": vitola,
            }
        )
        used_urls.add(url)
        saved += 1
        idx += 1
        dims = f"{qa.width}x{qa.height}" if qa.width else "?"
        print(f"  ✓ [{source}] {rel} ({qa.bytes // 1024} KB {dims} score={qa.score:.1f})")
    return saved


def fetch_one(
    row: dict[str, str],
    api_key: str,
    per_cigar: int,
    sleep_s: float,
    labels: list[dict[str, str]],
    sources: list[str],
) -> int:
    brand, line, vitola = row["brand"], row["line"], row["vitola"]
    slug = slugify(brand, line, vitola)
    have = already_have_for(slug, labels)
    if have >= per_cigar:
        print(f"= skip {slug} (already {have} KEEP)")
        return 0

    need = per_cigar - have
    print(f"> {slug} need {need} more (have {have})")
    used_urls: set[str] = set()
    saved = 0
    # Round-robin sources so we don't fill entirely from one site
    while saved < need:
        progressed = False
        for source in sources:
            remaining = need - saved
            if remaining <= 0:
                break
            # Take a few from each source per pass
            chunk = max(1, min(3, remaining))
            try:
                n = fetch_from_source(
                    source, row, api_key, chunk, sleep_s, labels, used_urls
                )
            except urllib.error.HTTPError as exc:
                print(f"  ! [{source}] HTTP {exc.code}", file=sys.stderr)
                n = 0
            except Exception as exc:  # noqa: BLE001
                print(f"  ! [{source}] {exc}", file=sys.stderr)
                n = 0
            if n:
                saved += n
                progressed = True
                write_labels(labels)
        if not progressed:
            break
    return saved


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--limit", type=int, default=0, help="Max catalog rows (0=all matched)")
    parser.add_argument("--per-cigar", type=int, default=8, help="KEEP images per SKU target")
    parser.add_argument("--brand", type=str, default=None)
    parser.add_argument("--line", type=str, default=None)
    parser.add_argument("--tier", type=str, default=None, help="S, A, B or comma list")
    parser.add_argument(
        "--sources",
        type=str,
        default="halfwheel,neptune,atlantic",
        help="Comma list of sources",
    )
    parser.add_argument("--sleep", type=float, default=0.8)
    parser.add_argument("--offset", type=int, default=0)
    parser.add_argument("--qa-only", action="store_true", help="Re-QA existing labels only")
    args = parser.parse_args()

    sources = [s.strip() for s in args.sources.split(",") if s.strip()]
    for s in sources:
        if s not in SOURCES:
            raise SystemExit(f"Unknown source {s}; choose from {SOURCES}")

    if args.qa_only:
        keep, rej = qa_existing_labels()
        print(f"QA done. keep={keep} quarantined={rej}")
        return

    api_key = load_api_key()
    catalog = load_catalog(args.brand, args.line, args.tier)
    if args.offset:
        catalog = catalog[args.offset :]
    if args.limit:
        catalog = catalog[: args.limit]
    if not catalog:
        raise SystemExit("No catalog rows matched filters.")

    IMAGES.mkdir(parents=True, exist_ok=True)
    # Clean weak legacy pulls before expanding
    print("Re-QA existing labels…")
    k, r = qa_existing_labels()
    print(f"  keep={k} quarantined={r}")

    labels = read_existing_labels()
    total = 0
    for row in catalog:
        try:
            total += fetch_one(row, api_key, args.per_cigar, args.sleep, labels, sources)
        except Exception as exc:  # noqa: BLE001
            print(f"  ! error: {exc}", file=sys.stderr)
        write_labels(labels)

    write_labels(labels)
    print(f"\nDone. Saved {total} new KEEP images. labels.csv rows: {len(read_existing_labels())}")
    print("Next: python3 ml/scripts/coverage_report.py && python3 ml/scripts/prepare_dataset.py")


if __name__ == "__main__":
    main()
