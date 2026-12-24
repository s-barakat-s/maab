#!/usr/bin/env python3
"""Rebuild Tafsir Center packs with editor footnotes split out.

Input packs embed the editor's apparatus inline between ¬ and ¥
(manuscript variants, hadith takhrij), markdown _emphasis_ in
al-Mukhtasar, and grouped-passage headers quoting the next ayah.

Output pack (schema v2):
  pack_info(resource_id, source_revision)
  tafsir(surah, ayah, text, footnotes)   -- text cleaned, footnotes kept

Usage: clean_tafsir_packs.py IN.sqlite OUT.sqlite
The app also cleans v1 packs at read time
(lib/features/quran/data/tafsir/maab_sqlite_tafsir_pack.dart), so v2
packs are for future hosting; until they are hosted, v1 + read-time
cleaning gives the same displayed text.
"""
import re
import sqlite3
import sys

FOOTNOTE = re.compile(r"¬([^¬¥]*)¥")
GROUPED_HEADER = re.compile(r"^\{([^}]*\(\d+\))\s[^}]*\(\d+\)\}")
EMPHASIS = re.compile(r"_([^_\n]+)_")
SEPARATOR = re.compile(r"(?m)^[ \t]*_{3,}[ \t]*$")


def split_text(raw: str) -> tuple[str, str]:
    text = GROUPED_HEADER.sub(r"{\1}", raw, count=1)
    notes: list[str] = []

    def take(match: re.Match) -> str:
        notes.append(match.group(1).strip())
        return ""

    while FOOTNOTE.search(text):
        text = FOOTNOTE.sub(take, text)
    text = text.replace("¬", "").replace("¥", "")
    text = EMPHASIS.sub(r"\1", text)
    text = SEPARATOR.sub("", text)
    text = re.sub(r"[ \t]{2,}", " ", text)
    text = re.sub(r"\n{3,}", "\n\n", text).strip()
    return text, "\n".join(n for n in notes if n)


def main() -> None:
    src_path, out_path = sys.argv[1], sys.argv[2]
    src = sqlite3.connect(f"file:{src_path}?mode=ro", uri=True)
    info = src.execute(
        "SELECT resource_id, source_revision FROM pack_info"
    ).fetchone()
    rows = src.execute("SELECT surah, ayah, text FROM tafsir ORDER BY surah, ayah")
    out = sqlite3.connect(out_path)
    out.executescript(
        """
        DROP TABLE IF EXISTS pack_info;
        DROP TABLE IF EXISTS tafsir;
        CREATE TABLE pack_info(resource_id TEXT, source_revision TEXT);
        CREATE TABLE tafsir(surah INTEGER, ayah INTEGER, text TEXT,
                            footnotes TEXT, PRIMARY KEY(surah, ayah));
        """
    )
    out.execute("INSERT INTO pack_info VALUES (?, ?)", info)
    cleaned = []
    for surah, ayah, raw in rows:
        text, notes = split_text(raw)
        if not text:
            raise SystemExit(f"empty after cleaning: {surah}:{ayah}")
        cleaned.append((surah, ayah, text, notes))
    out.executemany("INSERT INTO tafsir VALUES (?, ?, ?, ?)", cleaned)
    out.execute("PRAGMA user_version = 2")
    out.commit()
    out.execute("VACUUM")
    out.close()
    print(f"{info[0]}: {len(cleaned)} entries -> {out_path}")


if __name__ == "__main__":
    main()
