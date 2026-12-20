#!/usr/bin/env python3
"""Quality gate for cigar-band training images.

Accepts paths or bytes; returns keep/reject with reasons.
Uses Pillow when available; falls back to header-only size checks.
"""

from __future__ import annotations

import re
import struct
from dataclasses import dataclass
from pathlib import Path

MIN_BYTES = 80_000
MIN_SHORT_SIDE = 400
MIN_LONG_SIDE = 500

REJECT_NAME_RE = re.compile(
    r"(logo|headshot|avatar|icon|sprite|adserve|adfyre|onesignal|favicon|"
    r"badge|banner|button|pixel|tracking|emoji|gravatar|halfwheelwide|"
    r"disqus|placeholder|hwinstagram|instagram|booth-ipcpr|ipcpr|"
    r"thumb_|sampler|freedom-sampler|rights-of-america|sponsor|"
    r"vitolas?\b|closed-?box|box-1|box-2|open-box)",
    re.I,
)

BAND_HINT_RE = re.compile(
    r"(band|close[-_]?up|ring|cigar|stick|review|-\d+\.(?:jpe?g|png|webp)$)",
    re.I,
)


@dataclass
class QAResult:
    keep: bool
    score: float
    width: int | None
    height: int | None
    bytes: int
    reasons: list[str]


def _png_size(data: bytes) -> tuple[int, int] | None:
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    w, h = struct.unpack(">II", data[16:24])
    return int(w), int(h)


def _jpeg_size(data: bytes) -> tuple[int, int] | None:
    if len(data) < 4 or data[:2] != b"\xff\xd8":
        return None
    i = 2
    while i + 9 < len(data):
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xD8, 0xD9):
            i += 2
            continue
        if marker == 0x01 or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        length = struct.unpack(">H", data[i + 2 : i + 4])[0]
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB):
            h, w = struct.unpack(">HH", data[i + 5 : i + 9])
            return int(w), int(h)
        i += 2 + length
    return None


def _webp_size(data: bytes) -> tuple[int, int] | None:
    if len(data) < 30 or data[:4] != b"RIFF" or data[8:12] != b"WEBP":
        return None
    if data[12:16] == b"VP8 " and len(data) >= 30:
        w = struct.unpack("<H", data[26:28])[0] & 0x3FFF
        h = struct.unpack("<H", data[28:30])[0] & 0x3FFF
        return int(w), int(h)
    if data[12:16] == b"VP8L" and len(data) >= 25:
        bits = struct.unpack("<I", data[21:25])[0]
        w = (bits & 0x3FFF) + 1
        h = ((bits >> 14) & 0x3FFF) + 1
        return int(w), int(h)
    return None


def image_dimensions(data: bytes) -> tuple[int, int] | None:
    try:
        from PIL import Image  # type: ignore
        from io import BytesIO

        with Image.open(BytesIO(data)) as im:
            return int(im.width), int(im.height)
    except Exception:  # noqa: BLE001
        pass
    return _jpeg_size(data) or _png_size(data) or _webp_size(data)


def score_filename(name: str, brand: str = "", line: str = "") -> float:
    lower = name.lower()
    score = 0.0
    if REJECT_NAME_RE.search(lower):
        return -10.0
    if BAND_HINT_RE.search(lower):
        score += 2.0
    for token in re.split(r"\W+", brand.lower()):
        if len(token) > 2 and token in lower:
            score += 1.5
    for token in re.split(r"\W+", line.lower()):
        if len(token) > 2 and token in lower:
            score += 1.5
    if "box" in lower and "band" not in lower:
        score -= 2.0
    return score


def evaluate_image(
    data: bytes,
    *,
    filename: str = "",
    brand: str = "",
    line: str = "",
    min_bytes: int = MIN_BYTES,
    min_short: int = MIN_SHORT_SIDE,
) -> QAResult:
    reasons: list[str] = []
    nbytes = len(data)
    name_score = score_filename(filename or "", brand, line)
    if name_score <= -8:
        return QAResult(False, name_score, None, None, nbytes, ["reject_filename"])
    if nbytes < min_bytes:
        return QAResult(False, float(nbytes), None, None, nbytes, ["too_small_bytes"])

    dims = image_dimensions(data)
    width = height = None
    dim_score = 0.0
    if dims:
        width, height = dims
        short, long = min(width, height), max(width, height)
        if short < min_short or long < MIN_LONG_SIDE:
            return QAResult(
                False, float(short), width, height, nbytes, ["too_small_dimensions"]
            )
        # Prefer landscape/portrait product shots over tiny squares
        dim_score = min(short / 800.0, 1.5) + min(long / 1200.0, 1.0)
        if short >= 800:
            reasons.append("hires")
    else:
        reasons.append("dims_unknown")
        dim_score = 0.3

    score = name_score + dim_score + min(nbytes / 400_000.0, 1.5)
    keep = score >= 1.0
    if keep:
        reasons.append("keep")
    else:
        reasons.append("low_score")
    return QAResult(keep, score, width, height, nbytes, reasons)


def evaluate_path(path: Path, brand: str = "", line: str = "") -> QAResult:
    data = path.read_bytes()
    return evaluate_image(data, filename=path.name, brand=brand, line=line)
