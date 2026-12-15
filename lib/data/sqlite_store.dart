import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../domain/life_record.dart';
import 'record_store.dart';

class SqliteStore implements RecordStore {
  SqliteStore({DatabaseFactory? factory, String? databasePath})
      : _factory = factory, _databasePath = databasePath;

  final DatabaseFactory? _factory;
  final String? _databasePath;
  Future<Database>? _database;

  Future<Database> get _db => _database ??= _open();

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final location = _databasePath ??
        path.join(await factory.getDatabasesPath(), 'life_manager.db');
    return factory.openDatabase(location, options: OpenDatabaseOptions(
      version: 2,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute("ALTER TABLE records ADD COLUMN details TEXT NOT NULL DEFAULT '{}'");
        }
      },
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE records (
            id TEXT PRIMARY KEY NOT NULL,
            kind TEXT NOT NULL,
            local_date TEXT NOT NULL,
            occurred_at TEXT NOT NULL,
            timezone TEXT NOT NULL,
            title TEXT NOT NULL,
            note TEXT NOT NULL,
            privacy TEXT NOT NULL,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            details TEXT NOT NULL DEFAULT '{}'
          )
        ''');
        await db.execute(
          'CREATE INDEX records_date_idx ON records(local_date, kind)',
        );
        await db.execute(
          'CREATE TABLE settings (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)',
        );
      },
    ));
  }

  Future<void> close() async {
    final pending = _database;
    if (pending == null) return;
    await (await pending).close();
    _database = null;
  }

  @override
  Future<List<LifeRecord>> listRecords() async {
    final db = await _db;
    final rows = await db.query('records',
        orderBy: 'local_date DESC, created_at DESC');
    return rows.map(LifeRecord.fromMap).toList();
  }

  @override
  Future<void> saveRecord(LifeRecord record) async {
    final db = await _db;
    await db.insert('records', record.toMap());
  }

  @override
  Future<void> updateRecord(LifeRecord record) async {
    final db = await _db;
    final changed = await db.update('records', record.toMap(),
        where: 'id = ?', whereArgs: [record.id]);
    if (changed != 1) throw StateError('Record not found');
  }

  @override
  Future<void> completeTask(LifeRecord completed, LifeRecord next) async {
    final db = await _db;
    await db.transaction((txn) async {
      final changed = await txn.update('records', completed.toMap(),
        where: 'id = ?', whereArgs: [completed.id]);
      if (changed != 1) throw StateError('Record not found');
      // A collision must roll back completion too; never overwrite user data.
      await txn.insert('records', next.toMap());
    });
  }

  @override
  Future<void> deleteRecord(String id) async {
    final db = await _db;
    final changed = await db.delete('records', where: 'id = ?', whereArgs: [id]);
    if (changed != 1) throw StateError('Record not found');
  }

  @override
  Future<int> importRecords(List<LifeRecord> records) async {
    final db = await _db;
    return db.transaction((txn) async {
      var added = 0;
      for (final record in records) {
        final existing = await txn.query('records', columns: ['id'],
          where: 'id = ?', whereArgs: [record.id], limit: 1);
        if (existing.isNotEmpty) continue;
        await txn.insert('records', record.toMap());
        added++;
      }
      return added;
    });
  }

  @override
  Future<String?> readSetting(String key) async {
    final db = await _db;
    final rows = await db.query('settings',
        columns: ['value'], where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  @override
  Future<void> writeSetting(String key, String value) async {
    final db = await _db;
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
