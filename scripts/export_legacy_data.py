"""Back up a connected V0.0.1–V0.0.3 debug app without uninstalling or clearing it.

Requires Python 3 and Google's Android platform-tools (adb). The phone must be
unlocked and explicitly authorize USB debugging. All output stays on this PC.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import io
import json
from pathlib import Path
import shutil
import sqlite3
import subprocess
import tarfile
import tempfile

PACKAGE = 'com.lifemanager.life_manager'
MAX_BYTES = 50 * 1024 * 1024


def convert_archive(raw, destination):
    """Validate a database copy including its WAL, then export app-compatible JSON."""
    if len(raw) > MAX_BYTES:
        raise ValueError('Backup archive is too large')
    destination = Path(destination)
    if destination.exists():
        raise ValueError('Refusing to overwrite a backup')
    with tempfile.TemporaryDirectory(prefix='life_manager_backup_') as tmp:
        with tarfile.open(fileobj=io.BytesIO(raw)) as archive:
            names = set()
            for item in archive.getmembers():
                name = item.name.removeprefix('./')
                if name not in ('databases/life_manager.db', 'databases/life_manager.db-wal'):
                    continue
                if not item.isfile() or name in names or item.size > MAX_BYTES:
                    raise ValueError('Unsafe archive member')
                names.add(name)
                source = archive.extractfile(item)
                if source is None:
                    raise ValueError('Missing database data')
                (Path(tmp) / Path(name).name).write_bytes(source.read())
        database = Path(tmp) / 'life_manager.db'
        if not database.exists():
            raise ValueError('No Life Manager database found; keep the old app installed')
        # Open only a copied database. SQLite includes any uncheckpointed WAL.
        with sqlite3.connect(database) as db:
            if db.execute('PRAGMA integrity_check').fetchone()[0] != 'ok':
                raise ValueError('Database integrity check failed; keep the old app installed')
            version = db.execute('PRAGMA user_version').fetchone()[0]
            if version not in (1, 2):
                raise ValueError('Unsupported legacy database version')
            db.row_factory = sqlite3.Row
            rows = [dict(row) for row in db.execute('SELECT * FROM records ORDER BY id')]
            for row in rows:
                row.setdefault('details', '{}')
                json.loads(row['details'])
        payload = {'format': 'life_manager_backup', 'version': 1,
            'created_at': datetime.now(timezone.utc).isoformat(), 'records': rows}
        encoded = json.dumps(payload, ensure_ascii=False).encode('utf-8')
        if len(encoded) > 10 * 1024 * 1024 or len(rows) > 20000:
            raise ValueError('Backup exceeds current app import limits; raw archive retained')
        destination.write_bytes(encoded)
        return len(rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--adb', default='adb')
    parser.add_argument('--output', default='LifeManager-backups')
    args = parser.parse_args()
    adb = shutil.which(args.adb)
    if not adb:
        raise ValueError('adb not found. Download Google platform-tools and put adb.exe beside this tool.')
    devices = subprocess.check_output([adb, 'devices'], text=True).splitlines()[1:]
    ready = [line.split()[0] for line in devices if line.strip().endswith('\tdevice')]
    if len(ready) != 1:
        raise ValueError('Connect exactly one unlocked phone and approve its USB debugging prompt.')
    command = [adb, '-s', ready[0]]
    subprocess.run(command + ['shell', 'run-as', PACKAGE, 'pwd'], check=True, stdout=subprocess.DEVNULL)
    # Stop writes before copying DB + WAL together. No uninstall, clear, or restore commands.
    subprocess.run(command + ['shell', 'am', 'force-stop', PACKAGE], check=True)
    raw = subprocess.check_output(command + ['exec-out', 'run-as', PACKAGE, 'tar', '-cf', '-', 'databases'])
    output = Path(args.output) / datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    output.mkdir(parents=True, exist_ok=False)
    archive = output / 'original-database.tar'
    archive.write_bytes(raw)
    target = output / 'LifeManager-legacy-backup.json'
    count = convert_archive(raw, target)
    (output / 'SHA256SUMS.txt').write_text(''.join(
        hashlib.sha256(p.read_bytes()).hexdigest() + '  ' + p.name + '\n' for p in (archive, target)))
    print(f'Backup verified: {count} records. No record contents are printed.')
    print(f'Import this file in the new app: {target.resolve()}')
    print('The old app and its data are still installed. Keep both backup files private.')


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, subprocess.CalledProcessError, sqlite3.Error, tarfile.TarError) as error:
        print('Backup did not complete:', error)
        print('Do NOT uninstall the old app. Your existing app data has not been deleted.')
        raise SystemExit(1)
