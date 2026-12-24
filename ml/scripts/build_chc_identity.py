#!/usr/bin/env python3
"""Build the CHC cigar identity catalog used by on-device OCR and search.

Reads the bundled CHC humidor seeds and pairing archive, maps every named cigar
onto the local catalog, and writes:

  Humidor/Resources/Seed/chc_cigar_identity.json
  ml/catalog_seed.json          (appends previously missing SKUs)
  Humidor/Resources/Models/CigarBandGallery.json  (appends SKUs with 0 photos)

The Create ML band classifier cannot be retrained here: band photos are
gitignored and are not present, and the Decodo fetch key is not configured.
This script teaches the local text-identity path so every CHC name resolves.
"""

from __future__ import annotations

import hashlib
import json
import re
import unicodedata
import uuid
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
SEEDS = REPO / "Humidor" / "Resources" / "Seed" / "chc_pairing_seeds.json"
ARCHIVE = REPO / "Humidor" / "Resources" / "Seed" / "chc_pairing_archive.json"
CATALOG = REPO / "ml" / "catalog_seed.json"
IDENTITY = REPO / "Humidor" / "Resources" / "Seed" / "chc_cigar_identity.json"
GALLERY = REPO / "Humidor" / "Resources" / "Models" / "CigarBandGallery.json"

# Longest brand keys first. Values are the catalog spellings.
BRANDS: list[tuple[str, str]] = [
    ("dunbarton tobacco and trust", "Dunbarton Tobacco & Trust"),
    ("arturo fuente", "Arturo Fuente"),
    ("hoyo de monterrey", "Hoyo de Monterrey"),
    ("romeo y julieta", "Romeo y Julieta"),
    ("la flor dominicana", "La Flor Dominicana"),
    ("liga privada", "Liga Privada"),
    ("e p carrillo", "E.P. Carrillo"),
    ("eladio diaz", "Eladio Díaz"),
    ("leon jimenes", "León Jimenes"),
    ("ramon allones", "Ramon Allones"),
    ("aj fernandez", "AJ Fernandez"),
    ("aging room", "Aging Room"),
    ("el septimo", "El Septimo"),
    ("ferio tego", "Ferio Tego"),
    ("god of fire", "God of Fire"),
    ("h upmann", "H. Upmann"),
    ("jc newman", "JC Newman"),
    ("la aurora", "La Aurora"),
    ("my father", "My Father"),
    ("san cristobal", "San Cristobal"),
    ("sin compromiso", "Sin Compromiso"),
    ("the t3st", "The T3ST"),
    ("west tampa", "West Tampa"),
    ("davidoff", "Davidoff"),
    ("dunbarton", "Dunbarton Tobacco & Trust"),
    ("foundation", "Foundation"),
    ("montecristo", "Montecristo"),
    ("plasencia", "Plasencia"),
    ("partagas", "Partagas"),
    ("trinidad", "Trinidad"),
    ("camacho", "Camacho"),
    ("cohiba", "Cohiba"),
    ("padron", "Padron"),
    ("oliva", "Oliva"),
    ("room101", "Room101"),
    ("alfonso", "Alfonso"),
    ("atabey", "Atabey"),
    ("bandolero", "Bandolero"),
    ("bolivar", "Bolivar"),
    ("byron", "Byron"),
    ("fratello", "Fratello"),
    ("kelner", "Kelner"),
    ("powstanie", "Powstanie"),
    ("quesada", "Quesada"),
    ("zino", "Zino"),
    ("avo", "Avo"),
    ("lfd", "La Flor Dominicana"),
]

VITOLAS: list[tuple[str, str]] = [
    ("robusto extra 2008", "Robusto Extra 2008"),
    ("double robusto", "Double Robusto"),
    ("corona gorda", "Corona Gorda"),
    ("wide churchill", "Wide Churchill"),
    ("gran perfecto", "Gran Perfecto"),
    ("short story", "Short Story"),
    ("toro gordo", "Toro Gordo"),
    ("gran toro", "Gran Toro"),
    ("belicoso", "Belicoso"),
    ("churchill", "Churchill"),
    ("perfecto", "Perfecto"),
    ("figurado", "Figurado"),
    ("torpedo", "Torpedo"),
    ("robusto", "Robusto"),
    ("corona", "Corona"),
    ("toro", "Toro"),
]

# CHC names that already correspond to a catalog SKU, or a known line.
OVERRIDES: dict[str, tuple[str, str, str]] = {
    "opus x": ("Arturo Fuente", "OpusX", "Perfecxion X"),
    "opus x perfecxion": ("Arturo Fuente", "OpusX", "Perfecxion X"),
    "arturo fuente opus x": ("Arturo Fuente", "OpusX", "Perfecxion X"),
    "melanio figurado": ("Oliva", "Serie V Melanio", "Figurado"),
    "cohiba no cubano": ("Cohiba", "Non-Cuban", "Non-Cuban"),
    "davidoff no 3": ("Davidoff", "Aniversario", "No. 3"),
    "davidoff late hour": ("Davidoff", "Winston Churchill", "The Late Hour Robusto"),
    "davidoff late hour robusto": ("Davidoff", "Winston Churchill", "The Late Hour Robusto"),
    "davidoff winston churchill toro": ("Davidoff", "Winston Churchill", "The Raconteur Toro"),
    "cohiba behike 52": ("Cohiba", "Behike", "BHK 52"),
    "cohiba behike 54": ("Cohiba", "Behike", "BHK 54"),
    "cohiba behike 56": ("Cohiba", "Behike", "BHK 56"),
    "cohiba esplendidos": ("Cohiba", "Esplendidos", "Churchill"),
    "cohiba siglo vi": ("Cohiba", "Siglo VI", "Siglo VI"),
    "cohiba robusto": ("Cohiba", "Robusto", "Robusto"),
    "padron 1964 exclusivo": ("Padron", "1964 Anniversary", "Exclusivo"),
    "arturo fuente hemingway short story": ("Arturo Fuente", "Hemingway", "Short Story"),
    "arturo fuente don carlos robusto": ("Arturo Fuente", "Don Carlos", "Robusto"),
    "liga privada no 9 robusto": ("Liga Privada", "No. 9", "Robusto"),
    "liga privada t52 belicoso": ("Liga Privada", "T52", "Belicoso"),
    "trinidad fundadores": ("Trinidad", "Fundadores", "Fundadores"),
    "romeo y julieta churchill": ("Romeo y Julieta", "Churchill", "Churchill"),
    "romeo y julieta wide churchill": ("Romeo y Julieta", "Wide Churchill", "Wide Churchill"),
    "ramon allones specially selected": ("Ramon Allones", "Specially Selected", "Robusto"),
    "davidoff escurio robusto": ("Davidoff", "Escurio", "Robusto"),
    "davidoff yamasa robusto": ("Davidoff", "Yamasa", "Robusto"),
    "davidoff signature": ("Davidoff", "Signature", "No. 2"),
    "oliva connecticut": ("Oliva", "Connecticut Reserve", "Robusto"),
    "oliva v": ("Oliva", "Serie V", "Double Robusto"),
    "plasencia alma fuerte": ("Plasencia", "Alma Fuerte", "Generacion V"),
    "plasencia alma del campo": ("Plasencia", "Alma del Campo", "Tribu"),
    "my father the judge": ("My Father", "The Judge", "Grand Robusto"),
}

CUBAN_BRANDS = {
    "Cohiba",
    "Trinidad",
    "Bolivar",
    "Romeo y Julieta",
    "Ramon Allones",
    "Montecristo",
    "H. Upmann",
    "Hoyo de Monterrey",
    "Partagas",
}

LINE_TITLES = {
    "behike": "Behike",
    "opus x": "OpusX",
    "siglo vi": "Siglo VI",
    "no 9": "No. 9",
    "no 25": "No. 25",
    "connecticut no 25": "Connecticut No. 25",
    "1964 anniversary": "1964 Anniversary",
    "winston churchill": "Winston Churchill",
    "serie v melanio": "Serie V Melanio",
    "the late hour robusto": "The Late Hour Robusto",
    "quattro nicaragua": "Quattro Nicaragua",
    "before after": "Before & After",
    "clasico": "Clásico",
    "gran seleccion": "Gran Selección",
}


def fold(value: str) -> str:
    value = unicodedata.normalize("NFKD", value)
    value = "".join(ch for ch in value if not unicodedata.combining(ch))
    value = value.lower().replace("’", "'").replace("&", " ")
    value = value.replace("opusx", "opus x").replace("lfd ", "la flor dominicana ")
    value = re.sub(r"[^a-z0-9]+", " ", value)
    return re.sub(r"\s+", " ", value).strip()


def stable_cigar_id(brand: str, line: str, vitola: str) -> str:
    key = f"humidor.catalog.{brand.strip().lower()}|{line.strip().lower()}|{vitola.strip().lower()}"
    digest = hashlib.md5(key.encode("utf-8")).digest()
    raw = bytearray(digest)
    raw[6] = (raw[6] & 0x0F) | 0x30
    raw[8] = (raw[8] & 0x3F) | 0x80
    return str(uuid.UUID(bytes=bytes(raw)))


def title_line(folded: str, original_line: str) -> str:
    if folded in LINE_TITLES:
        return LINE_TITLES[folded]
    cleaned = original_line.strip(" -")
    return cleaned if cleaned else folded.title()


def parse_name(name: str) -> tuple[str, str, str]:
    key = fold(name)
    if key in OVERRIDES:
        return OVERRIDES[key]

    brand = None
    brand_key = ""
    for candidate, display in BRANDS:
        if key == candidate or key.startswith(candidate + " "):
            brand = display
            brand_key = candidate
            break
    if brand is None:
        return ("CHC", name, "Reference")

    rest_key = key[len(brand_key) :].strip()
    # Drop a parenthetical vitola marker from the folded remainder.
    rest_key = re.sub(r"\s+", " ", rest_key).strip()

    vitola = ""
    vitola_key = ""
    for folded_vitola, display_vitola in VITOLAS:
        if rest_key == folded_vitola:
            vitola = display_vitola
            vitola_key = folded_vitola
            break
        if rest_key.endswith(" " + folded_vitola):
            prefix = rest_key[: -len(folded_vitola)].strip()
            # "Winston Churchill" is a line, not a Churchill vitola of "Winston".
            if folded_vitola == "churchill" and prefix.endswith("winston"):
                continue
            vitola = display_vitola
            vitola_key = folded_vitola
            rest_key = prefix
            break

    if not rest_key:
        line_folded = fold(vitola) if vitola else fold(brand)
        line = vitola if vitola else brand
    else:
        line_folded = rest_key
        line = title_line(rest_key, _original_line(name, brand_key, vitola_key))

    if not vitola:
        vitola = "Reference"
    return brand, line, vitola


def _original_line(name: str, brand_key: str, vitola_key: str) -> str:
    """Recover the line spelling from the CHC name, without brand or vitola."""
    working = name.strip()
    working = re.sub(r"\([^)]*\)", " ", working).strip()
    folded_words = fold(working).split()
    brand_words = brand_key.split()
    if folded_words[: len(brand_words)] == brand_words:
        # Remove the same number of leading words from the original name.
        original_words = working.split()
        working = " ".join(original_words[len(brand_words) :]).strip()
    if vitola_key:
        pattern = re.compile(re.escape(vitola_key).replace(r"\ ", r"\s+") + r"$", re.I)
        # Match against a folded copy, then trim the original by word count.
        vitola_words = vitola_key.split()
        words = working.split()
        if fold(" ".join(words[-len(vitola_words) :])) == vitola_key:
            working = " ".join(words[: -len(vitola_words)]).strip()
        else:
            working = pattern.sub("", fold(working)).strip() or working
    return working.strip(" -")


def country_for(brand: str, name: str, seed_origin: str | None) -> str | None:
    if seed_origin:
        return seed_origin
    folded = fold(name)
    if brand == "Cohiba" and ("royale" in folded or "no cubano" in folded or "non cuban" in folded):
        return "Dominican Republic"
    if brand in CUBAN_BRANDS and brand != "Cohiba":
        return "Cuba"
    if brand == "Cohiba" and "royale" not in folded:
        return "Cuba"
    if brand in {"León Jimenes", "Arturo Fuente", "Davidoff", "Avo", "La Aurora", "Kelner"}:
        return "Dominican Republic"
    if brand in {"Padron", "Oliva", "My Father", "Liga Privada", "Plasencia", "Foundation", "Aging Room"}:
        return "Nicaragua"
    if brand in {"Camacho", "E.P. Carrillo"}:
        return "Honduras" if brand == "Camacho" else "Dominican Republic"
    return None


def strength_for(intensity: int | None) -> str | None:
    if intensity is None:
        return None
    if intensity <= 4:
        return "Mild"
    if intensity <= 6:
        return "Medium"
    if intensity <= 7:
        return "Medium-Full"
    return "Full"


def sku_key(brand: str, line: str, vitola: str) -> tuple[str, str, str]:
    return (fold(brand), fold(line), fold(vitola))


def line_matches(rows, brand: str, line: str) -> list[dict]:
    """Line-only CHC names, such as 'Padrón 1964', map onto existing SKUs of that line."""
    tokens = [token for token in fold(line).split() if token not in {"reference", "the"} and len(token) > 1]
    if not tokens:
        return []
    brand_key = fold(brand)
    matched = []
    for row in rows:
        if fold(row["brand"]) != brand_key:
            continue
        hay = set(fold(f"{row['line']} {row['vitola']}").split())
        if all(token in hay for token in tokens):
            matched.append(row)
    return matched


def main() -> int:
    seeds = json.loads(SEEDS.read_text())
    archive = json.loads(ARCHIVE.read_text())
    catalog = json.loads(CATALOG.read_text())
    # Re-running must keep CHC rows in the identity file even after they were appended.
    base_catalog = [row for row in catalog if row.get("tier") != "CHC"]

    seed_meta = {fold(row["name"]): row for row in seeds["cigars"]}
    names = sorted(
        {row["name"] for row in seeds["cigars"]} | {row["cigar"] for row in archive["records"] if row.get("cigar")},
        key=str.lower,
    )

    known = {sku_key(row["brand"], row["line"], row["vitola"]): row for row in base_catalog}
    new_rows: list[dict] = []
    aliases: list[dict] = []

    for name in names:
        brand, line, vitola = parse_name(name)
        key = sku_key(brand, line, vitola)
        meta = seed_meta.get(fold(name), {})
        targets: list[dict] = []
        if key in known:
            targets = [known[key]]
        elif vitola == "Reference":
            targets = line_matches(known.values(), brand, line)
        if not targets:
            row = {
                "brand": brand,
                "line": line,
                "vitola": vitola,
                "tier": "CHC",
                "country": country_for(brand, name, meta.get("origin") or None),
                "strength": strength_for(meta.get("intensity")),
            }
            if brand == "Cohiba" and vitola == "BHK 56":
                row["lengthInches"] = 6.5
                row["ringGauge"] = 56
                row["wrapper"] = "Cuban"
            # "Reference" is only a matching sentinel. Show the line when the CHC name has no vitola.
            if row["vitola"] == "Reference":
                row["vitola"] = row["line"]
            key = sku_key(row["brand"], row["line"], row["vitola"])
            known[key] = row
            new_rows.append(row)
            targets = [row]
        for target in targets:
            aliases.append(
                {
                    "name": name,
                    "brand": target["brand"],
                    "line": target["line"],
                    "vitola": target["vitola"],
                }
            )
            aliases.append(
                {
                    "name": fold(name),
                    "brand": target["brand"],
                    "line": target["line"],
                    "vitola": target["vitola"],
                }
            )

    # Keep every target for a name. Drop only exact duplicate rows.
    deduped: list[dict] = []
    seen: set[tuple[str, str, str, str]] = set()
    for alias in aliases:
        marker = (fold(alias["name"]), alias["brand"], alias["line"], alias["vitola"])
        if not marker[0] or marker in seen:
            continue
        seen.add(marker)
        deduped.append(alias)

    identity = {
        "version": 1,
        "note": "CHC humidor and archive cigar names mapped onto the local identification catalog.",
        "cigars": [
            {
                "brand": row["brand"],
                "line": row["line"],
                "vitola": row["vitola"],
                "lengthInches": row.get("lengthInches"),
                "ringGauge": row.get("ringGauge"),
                "wrapper": row.get("wrapper"),
                "country": row.get("country"),
                "strength": row.get("strength"),
            }
            for row in new_rows
        ],
        "aliases": deduped,
    }
    IDENTITY.write_text(json.dumps(identity, indent=2, ensure_ascii=False) + "\n")

    # Keep training catalog in sync. Base rows stay first; CHC rows are rewritten.
    catalog = list(base_catalog)
    for row in new_rows:
        catalog.append({"brand": row["brand"], "line": row["line"], "vitola": row["vitola"], "tier": "CHC"})
    CATALOG.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n")
    appended = len(new_rows)

    gallery = json.loads(GALLERY.read_text())
    base_ids = {
        stable_cigar_id(row["brand"], row["line"], row["vitola"])
        for row in base_catalog
    }
    gallery["entries"] = [entry for entry in gallery["entries"] if entry["cigarId"] in base_ids]
    gallery_ids = {entry["cigarId"] for entry in gallery["entries"]}
    gallery_added = 0
    for row in new_rows:
        cigar_id = stable_cigar_id(row["brand"], row["line"], row["vitola"])
        if cigar_id in gallery_ids:
            continue
        gallery["entries"].append(
            {
                "cigarId": cigar_id,
                "brand": row["brand"],
                "line": row["line"],
                "vitola": row["vitola"],
                "imageCount": 0,
                "embeddings": [],
            }
        )
        gallery_ids.add(cigar_id)
        gallery_added += 1
    gallery["note"] = (
        "Class labels from Create ML map to these catalog IDs. "
        "CHC names without band photos are listed with imageCount 0 until a retrain. "
        "Fill embeddings after an embedding-model export; classifier path uses labels."
    )
    GALLERY.write_text(json.dumps(gallery, indent=2, ensure_ascii=False) + "\n")

    print(f"CHC names: {len(names)}")
    print(f"New catalog SKUs: {len(new_rows)}")
    print(f"Aliases: {len(deduped)}")
    print(f"catalog_seed.json now {len(catalog)} (appended {appended})")
    print(f"gallery entries now {len(gallery['entries'])} (appended {gallery_added})")
    missing = [alias["name"] for alias in deduped if fold(alias["name"]) not in {fold(n) for n in names} and fold(alias["name"]) not in {fold(n) for n in names}]
    unresolved = []
    alias_keys = {fold(alias["name"]) for alias in deduped}
    for name in names:
        if fold(name) not in alias_keys:
            unresolved.append(name)
    if unresolved:
        print("UNRESOLVED", unresolved)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
