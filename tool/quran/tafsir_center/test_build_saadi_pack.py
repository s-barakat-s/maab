import sqlite3
import tempfile
import unittest
from contextlib import closing
from pathlib import Path

from build_saadi_pack import build, canonical_keys, extract_tafsir, read_only, sha256


class TafsirCenterImporterTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.source = self.root / "source.db"

    def make_source(self, rows):
        with closing(sqlite3.connect(self.source)) as db, db:
            db.execute("CREATE TABLE tafsir_saadi(sura INTEGER, aya INTEGER, tafsir TEXT)")
            db.execute("CREATE TABLE tafsir_other(sura INTEGER, aya INTEGER, tafsir TEXT)")
            db.execute("INSERT INTO tafsir_other VALUES (1, 1, 'not Saadi')")
            db.executemany("INSERT INTO tafsir_saadi VALUES (?, ?, ?)", rows)

    def test_exact_coverage_determinism_and_manifest(self):
        keys = canonical_keys()
        # The source assigns these two keys the same text explicitly.
        rows = [(s, a, "نص مشترك" if s == 1 and a <= 2 else f"نص {s}:{a}")
                for s, a in sorted(keys)]
        self.make_source(rows)
        a = build(self.source, self.root / "a", expected_source_sha256=sha256(self.source))
        b = build(self.source, self.root / "b", expected_source_sha256=sha256(self.source))
        self.assertEqual(a, b)
        artifact = self.root / "a" / a["artifact"]
        self.assertEqual(sha256(artifact), a["sha256"])
        self.assertEqual(artifact.stat().st_size, a["installedSizeBytes"])
        self.assertEqual(a["downloadSizeBytes"], a["installedSizeBytes"])
        with closing(read_only(artifact)) as db:
            self.assertEqual(db.execute("PRAGMA integrity_check").fetchall(), [("ok",)])
            self.assertEqual(db.execute("SELECT * FROM tafsir ORDER BY surah, ayah").fetchall(), rows)
            for key in [(1, 1), (2, 255), (4, 100), (112, 1), (114, 6)]:
                row = db.execute("SELECT text FROM tafsir WHERE surah=? AND ayah=?", key)
                self.assertEqual(row.fetchone()[0], dict(((s, a), t) for s, a, t in rows)[key])

    def test_rejects_invalid_duplicate_empty_or_broken_source(self):
        cases = [
            ([(1, 8, "text")], "Invalid AyahKey"),
            ([(1, 1, "a"), (1, 1, "b")], "Duplicate"),
            ([(1, 1, " ")], "Invalid tafsir text"),
            ([(1, 1, "<p>text</p>")], "Invalid tafsir text"),
            ([(1, 1, "\ufffd")], "Invalid tafsir text"),
            ([], "Incomplete coverage"),
        ]
        for rows, message in cases:
            with self.subTest(rows=rows):
                if self.source.exists():
                    self.source.unlink()
                self.make_source(rows)
                with self.assertRaisesRegex(ValueError, message):
                    extract_tafsir(self.source, {(1, 1)})

    def test_extracts_each_expected_arabic_column(self):
        with closing(sqlite3.connect(self.source)) as db, db:
            db.executescript("""
                CREATE TABLE QuranTafseer (
                    id INTEGER, surahNo INTEGER, ayahNo INTEGER,
                    Mukhtasaren TEXT, Mukhtasarar TEXT, Mukhtasarbn TEXT
                );
                INSERT INTO QuranTafseer VALUES (1, 1, 1, 'en', 'المختصر', 'bn');
                CREATE TABLE tafsir_baghawy(sura INTEGER, aya INTEGER, tafsir TEXT);
                INSERT INTO tafsir_baghawy VALUES (1, 1, 'البغوي');
                CREATE TABLE tafsir_katheer(sura INTEGER, aya INTEGER, tafsir TEXT);
                INSERT INTO tafsir_katheer VALUES (1, 1, 'ابن كثير<br>فقرة&nbsp;أخرى</div>');
            """)
        for pack, expected in [
            ("mukhtasar", "المختصر"),
            ("baghawi", "البغوي"),
            ("ibn-kathir", "ابن كثير\nفقرة\u00a0أخرى"),
        ]:
            with self.subTest(pack=pack):
                self.assertEqual(extract_tafsir(self.source, {(1, 1)}, pack=pack),
                                 {(1, 1): expected})
        with closing(sqlite3.connect(self.source)) as db, db:
            db.execute("UPDATE tafsir_katheer SET tafsir='<em>unknown</em>'")
        with self.assertRaisesRegex(ValueError, "Invalid tafsir text"):
            extract_tafsir(self.source, {(1, 1)}, pack="ibn-kathir")

    def test_rejects_unknown_pack_and_mismatched_source_schema(self):
        self.make_source([(1, 1, "text")])
        with self.assertRaisesRegex(ValueError, "Unknown Tafsir Center pack"):
            extract_tafsir(self.source, {(1, 1)}, pack="unknown")
        with self.assertRaisesRegex(ValueError, "Missing source table or columns"):
            extract_tafsir(self.source, {(1, 1)}, pack="mukhtasar")
        with closing(sqlite3.connect(self.source)) as db, db:
            db.execute("CREATE TABLE QuranTafseer (surahNo, ayahNo, Mukhtasaren)")
        with self.assertRaisesRegex(ValueError, "Missing source table or columns"):
            extract_tafsir(self.source, {(1, 1)}, pack="mukhtasar")

    def test_rejects_invalid_utf8(self):
        self.make_source([(1, 1, "text")])
        with closing(sqlite3.connect(self.source)) as db, db:
            db.execute("UPDATE tafsir_saadi SET tafsir = CAST(x'80' AS TEXT)")
        with self.assertRaises(sqlite3.OperationalError):
            extract_tafsir(self.source, {(1, 1)})

    def test_rejects_unpinned_source(self):
        self.make_source([(1, 1, "text")])
        with self.assertRaisesRegex(ValueError, "pinned revision"):
            build(self.source, self.root / "output")
