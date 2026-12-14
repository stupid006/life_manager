import importlib.util
import io
import json
from pathlib import Path
import sqlite3
import tarfile
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('legacy', Path(__file__).resolve().parents[1] / 'export_legacy_data.py')
legacy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(legacy)


class LegacyExportTests(unittest.TestCase):
    def test_wal_records_are_included_and_export_does_not_modify_source(self):
        with tempfile.TemporaryDirectory() as tmp:
            dbpath = Path(tmp) / 'life_manager.db'
            db = sqlite3.connect(dbpath)
            try:
                db.execute('PRAGMA journal_mode=WAL')
                db.execute('PRAGMA user_version=2')
                db.execute('CREATE TABLE records (id TEXT, details TEXT)')
                db.commit()
                db.execute("INSERT INTO records VALUES ('synthetic', '{}')")
                db.commit()
                raw = io.BytesIO()
                with tarfile.open(fileobj=raw, mode='w') as archive:
                    for p in [dbpath, Path(str(dbpath) + '-wal')]:
                        archive.add(p, arcname='databases/' + p.name)
                result = Path(tmp) / 'out.json'
                self.assertEqual(legacy.convert_archive(raw.getvalue(), result), 1)
                self.assertEqual(json.loads(result.read_text())['records'][0]['id'], 'synthetic')
                self.assertEqual(db.execute('SELECT count(*) FROM records').fetchone()[0], 1)
                with self.assertRaises(ValueError):
                    legacy.convert_archive(raw.getvalue(), result)
            finally:
                db.close()

    def test_rejects_missing_db_and_symlinks(self):
        for symlink in (False, True):
            raw = io.BytesIO()
            with tarfile.open(fileobj=raw, mode='w') as archive:
                if symlink:
                    item = tarfile.TarInfo('databases/life_manager.db')
                    item.type = tarfile.SYMTYPE
                    item.linkname = '/etc/passwd'
                    archive.addfile(item)
            with tempfile.TemporaryDirectory() as tmp, self.assertRaises(ValueError):
                legacy.convert_archive(raw.getvalue(), Path(tmp) / 'out.json')


if __name__ == '__main__':
    unittest.main()
