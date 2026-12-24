"""Verify QuranEnc SQLite downloads against Maab's translation schema."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
import hashlib
import json
from pathlib import Path
import sqlite3
import subprocess
from urllib.parse import urlparse
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[3]
REFERENCE = ROOT / "quran_resources/tanzil_simple_1_1_copy/quran-simple.xml"
LANGUAGE_NAMES = {
    "fr": "الفرنسية", "de": "الألمانية", "es": "الإسبانية",
    "pt": "البرتغالية", "tr": "التركية", "ur": "الأردية",
    "fa": "الفارسية", "id": "الإندونيسية", "bn": "البنغالية",
    "hi": "الهندية", "zh": "الصينية", "sw": "السواحيلية", "nl": "الهولندية",
}


def expected_keys():
    return [(int(s.attrib["index"]), int(a.attrib["index"]))
            for s in ET.parse(REFERENCE).getroot().findall("sura")
            for a in s.findall("aya")]


def verify(key, metadata, directory, keys):
    try:
        if not metadata or not metadata.get("database_url"):
            raise ValueError("Official metadata has no SQLite download")
        archive = urlparse(metadata["database_url"])
        if (archive.scheme, archive.netloc, archive.path) != (
            "https", "quranenc.com", f"/downloads/sqlite/{key}.zip"
        ):
            raise ValueError("Unexpected official database URL")
        url = f"https://quranenc.com/downloads/sqlite/{key}.sqlite"
        file = directory / f"{key}.sqlite"
        if not file.exists():
            draft = file.with_suffix(".part")
            try:
                result = subprocess.run(
                    ["curl.exe", "-fsSL", "--max-time", "60", "-o", str(draft),
                     "-w", "%{http_code}", url],
                    capture_output=True, text=True,
                )
                if result.returncode or result.stdout != "200":
                    raise ValueError(f"Raw SQLite HTTP {result.stdout}: {result.stderr.strip()}")
                draft.replace(file)
            finally:
                draft.unlink(missing_ok=True)
        with closing(sqlite3.connect(file.resolve().as_uri() + "?mode=ro&immutable=1", uri=True)) as db:
            if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                raise ValueError("SQLite integrity check failed")
            columns = [r[1] for r in db.execute("PRAGMA table_info(translations)")]
            if columns != ["id", "sura", "aya", "translation", "footnotes"]:
                raise ValueError(f"Unsupported translations columns: {columns}")
            rows = db.execute("SELECT sura, aya, translation, footnotes FROM translations ORDER BY sura, aya").fetchall()
            if [(s, a) for s, a, _, _ in rows] != keys:
                raise ValueError(f"Invalid, missing or duplicate verse keys ({len(rows)} rows)")
            if any(not isinstance(t, str) or not t.strip() or
                   (f is not None and not isinstance(f, str)) for _, _, t, f in rows):
                raise ValueError("Empty translation or unsupported text/footnote value")
        with file.open("rb") as source:
            digest = hashlib.file_digest(source, "sha256").hexdigest()
        return {**metadata, "sqlite_url": url, "bytes": file.stat().st_size,
                "sha256": digest, "coverage": len(rows)}
    except (OSError, ValueError, sqlite3.Error) as error:
        return {"key": key, "error": str(error)}


def dart_catalog(results):
    def literal(value):
        return json.dumps(value, ensure_ascii=False).replace("$", r"\$")

    specs = []
    for row in results:
        if "error" in row:
            continue
        locale = row["language_iso_code"]
        _, _, publisher = row["title"].partition(" - ")
        specs.append(f"""
  QuranTranslationPackageSpec(
    key: {literal(row["key"])},
    languageCode: {literal(locale)},
    languageName: {literal(LANGUAGE_NAMES[locale])},
    title: {literal(row["title"])},
    publisher: {literal(publisher or row["title"])},
    sourceName: 'QuranEnc',
    sourceVersion: {literal(row["version"])},
    sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch({row["last_update"] * 1000}, isUtc: true),
    downloadUri: Uri.parse({literal(row["sqlite_url"])}),
    downloadSizeBytes: {row["bytes"]},
    sourceSha256: {literal(row["sha256"])},
    expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
    isRtl: {str(row["direction"] == "rtl").lower()},
  ),""")
    return (
        "// Verified against QuranEnc's official list and raw SQLite downloads.\n"
        "import 'quran_translation.dart';\n\n"
        "final additionalQuranTranslations = List<QuranTranslationPackageSpec>.unmodifiable(["
        + "".join(specs) + "\n]);\n"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("metadata", type=Path)
    parser.add_argument("cache", type=Path)
    parser.add_argument("keys", nargs="+")
    parser.add_argument("--dart-output", type=Path)
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    metadata = {r["key"]: r for r in json.loads(
        args.metadata.read_text(encoding="utf-8-sig"))["translations"]}
    keys = expected_keys()
    with ThreadPoolExecutor(max_workers=5) as pool:
        results = list(pool.map(lambda k: verify(k, metadata.get(k), args.cache, keys),
                                dict.fromkeys(args.keys)))
    print(json.dumps(results, ensure_ascii=True, indent=2))
    if args.dart_output is not None:
        args.dart_output.write_text(dart_catalog(results), encoding="utf-8")


if __name__ == "__main__":
    main()
