#!/usr/bin/env python3
"""Pull public Instagram post images via Decodo and extract captions.

Usage:
  python3 ml/scripts/fetch_instagram_cigars.py cigarros_humos_cenizas
  python3 ml/scripts/fetch_instagram_cigars.py cigarros_humos_cenizas --limit 24
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any
from urllib.parse import urlparse

REPO = Path(__file__).resolve().parents[2]
ENV_FILE = REPO / ".decodo.env"
DECODO_SCRAPE = "https://data.decodo.com/v1/scrape"
UA = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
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
    raise SystemExit(f"Missing Decodo API key in {ENV_FILE}")


def decodo_post(payload: dict[str, Any], api_key: str, timeout: int = 180) -> dict[str, Any]:
    body = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        DECODO_SCRAPE,
        data=body,
        method="POST",
        headers={
            "Accept": "application/json",
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
            "User-Agent": UA,
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def scrape_html(page_url: str, api_key: str, proxy_pool: str = "residential") -> str:
    data = decodo_post(
        {
            "url": page_url,
            "headless": "html",
            "proxy_pool": proxy_pool,
        },
        api_key,
        timeout=180,
    )
    results = data.get("results") or [data]
    first = results[0] if isinstance(results, list) else results
    if not isinstance(first, dict):
        return ""
    return first.get("content") or ""


def unescape_ig(s: str) -> str:
    s = s.replace("\\/", "/").replace("\\u0026", "&")
    try:
        s = bytes(s, "utf-8").decode("unicode_escape")
    except Exception:
        pass
    return s


def extract_posts(html: str) -> list[dict[str, Any]]:
    """Best-effort extract of image URLs + captions from IG HTML/JSON embeds."""
    posts: list[dict[str, Any]] = []
    seen: set[str] = set()

    # Classic GraphQL shape
    for m in re.finditer(
        r'"display_url"\s*:\s*"(https:[^"]+)".{0,800}?"edge_media_to_caption".*?"text"\s*:\s*"(.*?)"\s*}',
        html,
        re.S,
    ):
        url = unescape_ig(m.group(1))
        caption = unescape_ig(m.group(2))
        if url in seen:
            continue
        seen.add(url)
        posts.append({"image_url": url, "caption": caption, "source": "display_url+caption"})

    # display_url alone
    for m in re.finditer(r'"display_url"\s*:\s*"(https:[^"]+)"', html):
        url = unescape_ig(m.group(1))
        if url in seen:
            continue
        seen.add(url)
        posts.append({"image_url": url, "caption": "", "source": "display_url"})

    # thumbnail_src
    for m in re.finditer(r'"thumbnail_src"\s*:\s*"(https:[^"]+)"', html):
        url = unescape_ig(m.group(1))
        if url in seen:
            continue
        seen.add(url)
        posts.append({"image_url": url, "caption": "", "source": "thumbnail_src"})

    # Newer Polaris / media dicts: image_versions2.candidates[].url
    for m in re.finditer(
        r'"image_versions2"\s*:\s*\{"candidates"\s*:\s*\[\{"width":(\d+),"height":(\d+),"url":"(https:[^"]+)"',
        html,
    ):
        url = unescape_ig(m.group(3))
        if url in seen:
            continue
        seen.add(url)
        posts.append(
            {
                "image_url": url,
                "caption": "",
                "source": "image_versions2",
                "width": int(m.group(1)),
                "height": int(m.group(2)),
            }
        )

    # Captions near code / pk
    captions = re.findall(r'"caption"\s*:\s*\{[^}]*?"text"\s*:\s*"(.*?)"', html)
    captions += re.findall(r'"accessibility_caption"\s*:\s*"(.*?)"', html)
    captions = [unescape_ig(c) for c in captions]

    # Pair leftover captions with posts missing them
    cap_i = 0
    for p in posts:
        if not p["caption"] and cap_i < len(captions):
            p["caption"] = captions[cap_i]
            cap_i += 1

    # Profile pic (optional)
    for m in re.finditer(r'"profile_pic_url_hd"\s*:\s*"(https:[^"]+)"', html):
        url = unescape_ig(m.group(1))
        if url not in seen:
            posts.insert(
                0,
                {
                    "image_url": url,
                    "caption": "(profile picture)",
                    "source": "profile_pic",
                },
            )
            seen.add(url)
        break

    return posts


def download(url: str, dest: Path, timeout: int = 60) -> bool:
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Referer": "https://www.instagram.com/"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            data = resp.read()
        if len(data) < 1500:
            return False
        dest.write_bytes(data)
        return True
    except Exception as e:
        print(f"  download fail: {e}", file=sys.stderr)
        return False


def guess_ext(url: str) -> str:
    path = urlparse(url).path.lower()
    for ext in (".jpg", ".jpeg", ".png", ".webp"):
        if ext in path:
            return ext if ext != ".jpeg" else ".jpg"
    return ".jpg"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("username")
    ap.add_argument("--limit", type=int, default=30)
    ap.add_argument("--proxy-pool", default="residential", choices=["standard", "residential"])
    args = ap.parse_args()

    username = args.username.lstrip("@")
    out_dir = REPO / "ml" / "datasets" / "instagram" / username
    images_dir = out_dir / "images"
    images_dir.mkdir(parents=True, exist_ok=True)

    api_key = load_api_key()
    profile_url = f"https://www.instagram.com/{username}/"
    print(f"Scraping {profile_url} via Decodo ({args.proxy_pool})...")

    html = scrape_html(profile_url, api_key, proxy_pool=args.proxy_pool)
    (out_dir / "raw.html").write_text(html)
    print(f"HTML bytes: {len(html)}")

    # Quick diagnostics
    for marker in (
        "Restricted profile",
        "edge_owner_to_timeline_media",
        "display_url",
        "image_versions2",
        "login_required",
    ):
        print(f"  marker {marker}: {html.count(marker)}")

    posts = extract_posts(html)
    print(f"Extracted candidates: {len(posts)}")

    # Prefer larger / non-profile first
    posts = [p for p in posts if p.get("source") != "profile_pic"] + [
        p for p in posts if p.get("source") == "profile_pic"
    ]
    posts = posts[: args.limit]

    catalog: list[dict[str, Any]] = []
    for i, post in enumerate(posts, 1):
        ext = guess_ext(post["image_url"])
        fname = f"{i:03d}{ext}"
        dest = images_dir / fname
        print(f"[{i}/{len(posts)}] {post['source']} -> {fname}")
        ok = download(post["image_url"], dest)
        entry = {
            "index": i,
            "filename": fname if ok else None,
            "path": str(dest.relative_to(REPO)) if ok else None,
            "image_url": post["image_url"],
            "caption": post.get("caption") or "",
            "source": post.get("source"),
            "downloaded": ok,
            "brand": None,
            "line": None,
            "vitola": None,
            "confidence": None,
            "id_notes": None,
        }
        catalog.append(entry)
        time.sleep(0.3)

    (out_dir / "catalog.json").write_text(json.dumps(catalog, indent=2, ensure_ascii=False))
    print(f"Wrote {out_dir / 'catalog.json'} ({sum(1 for c in catalog if c['downloaded'])} images)")


if __name__ == "__main__":
    main()
