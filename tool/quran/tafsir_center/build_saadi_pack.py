"""Build Maab tafsir packs from the pinned official Tafsir Center SQLite."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import tempfile
import xml.etree.ElementTree as ET
from contextlib import closing
from dataclasses import dataclass

REVISION = "dbbfa77518a724a10e72d8d7fd48d2d36a50fa9e"
SOURCE_URI = "https://huggingface.co/datasets/tafsircenter/tafsir-mcp-data"
SOURCE_URL = f"{SOURCE_URI}/resolve/{REVISION}/quran.db"
SOURCE_SHA256 = "10e61f615ab5e6a3440e8ecc8ba1dc2273d12cd9048752760fe53a44d191cc27"
CANONICAL_KEYS = (
    Path(__file__).resolve().parents[3]
    / "quran_resources/tanzil_simple_1_1_copy/quran-simple.xml"
)
COMMON_METADATA = {
    "contentType": "tafsir",
    "languageCode": "ar",
    "sourceName": "Tafsir Center for Quranic Studies",
    "sourceUri": SOURCE_URI,
    "sourceVersion": REVISION,
    "sourceRevisionDate": "2026-05-13",
    "packVersion": "1",
    "schemaVersion": 1,
    "license": "CC BY 4.0",
    "licenseUri": "https://creativecommons.org/licenses/by/4.0/",
    "attribution": "Tafsir Center for Quranic Studies (https://tafsir.net)",
    "numberingSystem": "kufi-6236",
}
HTML = re.compile(r"<(?:/?[a-z][a-z0-9-]*(?=[\s/>])|!--|!DOCTYPE)", re.I)


@dataclass(frozen=True)
class TafsirSource:
    columns: tuple[str, str, str]
    table: str
    resource_id: str
    title: str
    author: str
    version: str = "1"

    @property
    def filename(self):
        return f"{self.resource_id}-v{self.version}.sqlite"


STANDARD_COLUMNS = ("sura", "aya", "tafsir")
PACKS = {
    "saadi": TafsirSource(
        STANDARD_COLUMNS, "tafsir_saadi", "tafsir.saadi.ar",
        "تيسير الكريم الرحمن في تفسير كلام المنان", "عبد الرحمن بن ناصر السعدي",
    ),
    "mukhtasar": TafsirSource(
        ("surahNo", "ayahNo", "Mukhtasarar"), "QuranTafseer",
        "tafsir.mukhtasar.ar", "المختصر في تفسير القرآن الكريم",
        "مركز تفسير للدراسات القرآنية",
    ),
    "baghawi": TafsirSource(
        STANDARD_COLUMNS, "tafsir_baghawy", "tafsir.baghawi.ar",
        "معالم التنزيل", "الحسين بن مسعود البغوي",
    ),
    "ibn-kathir": TafsirSource(
        STANDARD_COLUMNS, "tafsir_katheer", "tafsir.ibn_kathir.ar",
        "تفسير القرآن العظيم", "إسماعيل بن عمر بن كثير",
    ),
}


def resolve_pack(pack):
    try:
        return PACKS[pack]
    except KeyError as error:
        raise ValueError(f"Unknown Tafsir Center pack: {pack}") from error


def normalize_ibn_kathir(text):
    # The pinned corpus contains only these HTML formatting tokens. Unknown
    # markup remains in the text and is rejected by the common validator.
    text = re.sub(r"</div>(?=\s*$)", "", text)
    return text.replace("<br>", "\n").replace("&nbsp;", "\u00a0")


def read_only(path):
    return sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)


def sha256(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def canonical_keys():
    keys = {
        (int(surah.attrib["index"]), int(ayah.attrib["index"]))
        for surah in ET.parse(CANONICAL_KEYS).getroot().findall("sura")
        for ayah in surah.findall("aya")
    }
    if len(keys) != 6236 or {surah for surah, _ in keys} != set(range(1, 115)):
        raise ValueError("Unexpected canonical Quran reference")
    return keys


def extract_tafsir(source, keys, *, pack="saadi"):
    config = resolve_pack(pack)
    surah_column, ayah_column, text_column = config.columns
    entries = {}
    with closing(read_only(source)) as db:
        columns = {row[1] for row in db.execute(f'PRAGMA table_info("{config.table}")')}
        if not set(config.columns).issubset(columns):
            raise ValueError(f"Missing source table or columns: {config.table}")
        for surah, ayah, text in db.execute(
            f'SELECT "{surah_column}", "{ayah_column}", "{text_column}" '
            f'FROM "{config.table}" ORDER BY 1, 2'
        ):
            key = (surah, ayah)
            if type(surah) is not int or type(ayah) is not int or key not in keys:
                raise ValueError(f"Invalid AyahKey {key}")
            if key in entries:
                raise ValueError(f"Duplicate AyahKey {key}")
            if pack == "ibn-kathir" and isinstance(text, str):
                text = normalize_ibn_kathir(text)
            if (not isinstance(text, str) or not text.strip()
                    or "\x00" in text or "\ufffd" in text or HTML.search(text)):
                raise ValueError(f"Invalid tafsir text at {key}")
            entries[key] = text
    if entries.keys() != keys:
        raise ValueError(f"Incomplete coverage: {len(entries)} of {len(keys)}")
    return entries


def build(source, output, *, pack="saadi", expected_source_sha256=SOURCE_SHA256):
    config = resolve_pack(pack)
    source_hash = sha256(source)
    if source_hash != expected_source_sha256:
        raise ValueError("Source SHA-256 does not match the pinned revision")
    entries = extract_tafsir(source, canonical_keys(), pack=pack)
    output.mkdir(parents=True, exist_ok=True)
    filename = config.filename
    artifact = output / filename
    manifest = artifact.with_name(artifact.stem + "-manifest.json")
    with tempfile.TemporaryDirectory(dir=output) as temp:
        draft = Path(temp) / filename
        with closing(sqlite3.connect(draft)) as db, db:
            db.executescript("""
                PRAGMA user_version = 1;
                CREATE TABLE pack_info (
                  resource_id TEXT NOT NULL, source_revision TEXT NOT NULL
                );
                CREATE TABLE tafsir (
                  surah INTEGER NOT NULL CHECK (surah BETWEEN 1 AND 114),
                  ayah INTEGER NOT NULL CHECK (ayah > 0),
                  text TEXT NOT NULL CHECK (length(trim(text)) > 0),
                  PRIMARY KEY (surah, ayah)
                ) WITHOUT ROWID;
            """)
            db.execute("INSERT INTO pack_info VALUES (?, ?)",
                       (config.resource_id, REVISION))
            db.executemany("INSERT INTO tafsir VALUES (?, ?, ?)", (
                (surah, ayah, entries[surah, ayah]) for surah, ayah in sorted(entries)
            ))
        with closing(read_only(draft)) as db:
            if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
                raise ValueError("Generated SQLite failed integrity_check")
            if (db.execute("PRAGMA user_version").fetchone() != (1,)
                    or db.execute("SELECT * FROM pack_info").fetchall()
                    != [(config.resource_id, REVISION)]):
                raise ValueError("Generated SQLite identity or schema mismatch")
            actual = {(s, a): text for s, a, text in db.execute("SELECT * FROM tafsir")}
            if actual != entries:
                raise ValueError("Generated SQLite differs from extracted content")
        size = draft.stat().st_size
        metadata = {
            **COMMON_METADATA,
            "resourceId": config.resource_id,
            "title": config.title,
            "author": config.author,
            "packVersion": config.version,
            "ayahCount": len(entries),
            "surahCount": 114,
            "mapping": "exact source AyahKey",
            "artifact": filename,
            "downloadSizeBytes": size,
            "installedSizeBytes": size,
            "sha256": sha256(draft),
            "provenance": {
                "sourceUrl": SOURCE_URL,
                "sourceSha256": source_hash,
                "sourceSizeBytes": source.stat().st_size,
                "sourceTable": config.table,
                "sourceColumns": config.columns,
                "extraction": f"{config.table}({', '.join(config.columns)}), ordered by AyahKey",
                "importerVersion": 2,
                "sqliteVersion": sqlite3.sqlite_version,
                "changes": (
                    "Converted <br> to LF and &nbsp; to U+00A0; removed orphan "
                    "closing </div> at the end of entries. Preserved commentary."
                    if pack == "ibn-kathir"
                    else "Copied commentary verbatim into the Maab SQLite schema."
                ),
            },
        }
        draft_manifest = Path(temp) / manifest.name
        draft_manifest.write_text(
            json.dumps(metadata, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8", newline="\n",
        )
        draft.replace(artifact)
        draft_manifest.replace(manifest)
    return metadata


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--pack", choices=PACKS, default="saadi")
    args = parser.parse_args()
    print(json.dumps(build(args.source, args.output, pack=args.pack), ensure_ascii=True, indent=2))
