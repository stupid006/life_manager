import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/sqlite_store.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('v4 legacy wish and workout survive v5 updates and database reopening', () async {
    final dir = await Directory.systemTemp.createTemp('life_manager_v5_');
    final store = SqliteStore(factory: databaseFactoryFfi, databasePath: path.join(dir.path, 'test.db'));
    addTearDown(() async { await store.close(); await dir.delete(recursive: true); });
    final oldWish = LifeRecord.create(id: 'legacy-wish', kind: RecordKind.wish,
      date: DateTime(2026, 12, 14), title: '旧愿望', note: '保留备注', private: true,
      details: {'category': '旅行'});
    final oldWorkout = LifeRecord.create(id: 'legacy-workout', kind: RecordKind.workout,
      date: DateTime(2026, 12, 14), title: '卧推', note: '', private: false,
      details: {'weight_grams': 42500, 'sets': 4, 'reps': 10});
    await store.saveRecord(oldWish);
    await store.saveRecord(oldWorkout);
    await store.writeSetting('theme', 'dark');
    await store.close();
    final loaded = (await store.listRecords()).firstWhere((r) => r.id == oldWish.id);
    expect(loaded.wishStatus, WishStatus.wishlist);
    await store.updateRecord(loaded.setWishStatus(WishStatus.fulfilled));
    await store.close();
    final records = await store.listRecords();
    final actual = records.firstWhere((r) => r.id == oldWish.id);
    expect(actual.wishStatus, WishStatus.fulfilled);
    expect(actual.createdAt, oldWish.createdAt);
    expect(actual.note, oldWish.note);
    expect(actual.isPrivate, isTrue);
    expect(records.firstWhere((r) => r.id == oldWorkout.id).toMap(), oldWorkout.toMap());
    expect(await store.readSetting('theme'), 'dark');
  });

  test('backup import skips existing IDs and rolls back the whole batch on failure', () async {
    final dir = await Directory.systemTemp.createTemp('life_manager_import_');
    final dbPath = path.join(dir.path, 'test.db');
    final store = SqliteStore(factory: databaseFactoryFfi, databasePath: dbPath);
    addTearDown(() async { await store.close(); await dir.delete(recursive: true); });
    LifeRecord record(String id) => LifeRecord.create(id: id, kind: RecordKind.diary,
      date: DateTime(2026, 12, 14), title: id, note: '', private: false);
    await store.saveRecord(record('original'));
    expect(await store.importRecords([record('original'), record('new')]), 1);
    final db = await databaseFactoryFfi.openDatabase(dbPath);
    await db.execute("CREATE TRIGGER reject_bad BEFORE INSERT ON records WHEN NEW.id = 'bad' BEGIN SELECT RAISE(ABORT, 'synthetic error'); END");
    await expectLater(store.importRecords([record('good'), record('bad')]), throwsA(isA<DatabaseException>()));
    await store.close();
    expect((await store.listRecords()).map((r) => r.id).toSet(), {'original', 'new'});
  });

  test('v2 tasks retain completion through database reopening and restoration', () async {
    final dir = await Directory.systemTemp.createTemp('life_manager_tasks_');
    final dbPath = path.join(dir.path, 'test.db');
    final store = SqliteStore(factory: databaseFactoryFfi, databasePath: dbPath);
    addTearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });
    final old = LifeRecord.create(id: 'legacy-task', kind: RecordKind.task,
      date: DateTime(2026, 12, 14), title: 'synthetic task', note: '', private: false,
      details: {'priority': '重要'});
    await store.saveRecord(old);
    await store.close();
    final loaded = (await store.listRecords()).single;
    expect(loaded.isTaskCompleted, isFalse);
    final completed = loaded.setTaskCompleted(true);
    await store.updateRecord(completed);
    await store.close();
    final actual = (await store.listRecords()).single;
    expect(actual.isTaskCompleted, isTrue);
    expect(actual.details['completed_at'], completed.details['completed_at']);
    expect(actual.details['priority'], '重要');
    expect(actual.id, old.id);
    expect(actual.createdAt, old.createdAt);
    await store.updateRecord(actual.setTaskCompleted(false));
    await store.close();
    final reopened = (await store.listRecords()).single;
    expect(reopened.isTaskCompleted, isFalse);
    expect(reopened.details['priority'], '重要');
  });

  test('v1 database migrates without losing records and settings', () async {
    final dir = await Directory.systemTemp.createTemp('life_manager_migration_');
    final dbPath = path.join(dir.path, 'test.db');
    final db = await databaseFactoryFfi.openDatabase(dbPath,
        options: OpenDatabaseOptions(version: 1, onCreate: (db, version) async {
      await db.execute('CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, kind TEXT NOT NULL, local_date TEXT NOT NULL, occurred_at TEXT NOT NULL, timezone TEXT NOT NULL, title TEXT NOT NULL, note TEXT NOT NULL, privacy TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)');
      await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)');
    }));
    final old = LifeRecord.create(id: 'old', kind: RecordKind.diary,
        date: DateTime(2026, 1, 1), title: 'old title', note: 'old note', private: true);
    await db.insert('records', old.toMap()..remove('details'));
    await db.insert('settings', {'key': 'theme', 'value': 'dark'});
    await db.close();
    final store = SqliteStore(factory: databaseFactoryFfi, databasePath: dbPath);
    addTearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });
    final loaded = (await store.listRecords()).single;
    expect(loaded.id, old.id);
    expect(loaded.note, old.note);
    expect(loaded.isPrivate, isTrue);
    expect(loaded.details, isEmpty);
    expect(await store.readSetting('theme'), 'dark');
    await store.updateRecord(loaded.edit(kind: loaded.kind, date: DateTime(2026, 1, 1),
        title: loaded.title, note: loaded.note, private: true, details: {'mood': '平静'}));
    expect((await store.listRecords()).single.details['mood'], '平静');
  });

  test('SQLite records and settings survive reopening, edits and deletion', () async {
    final dir = await Directory.systemTemp.createTemp('life_manager_test_');
    final dbPath = path.join(dir.path, 'test.db');
    SqliteStore open() => SqliteStore(factory: databaseFactoryFfi, databasePath: dbPath);
    var store = open();
    addTearDown(() async {
      await store.close();
      await dir.delete(recursive: true);
    });
    final original = LifeRecord.create(
      id: 'synthetic-id', kind: RecordKind.diary, date: DateTime(2026, 1, 1),
      title: 'synthetic record', note: '', private: false,
    );
    await store.saveRecord(original);
    await store.writeSetting('theme', 'dark');
    await store.close();
    store = open();
    expect((await store.listRecords()).single.title, original.title);
    expect(await store.readSetting('theme'), 'dark');
    final edited = original.edit(
      kind: RecordKind.wish, date: DateTime(2026, 1, 2),
      title: 'edited', note: 'note', private: true, details: {'category': '旅行'},
    );
    await store.updateRecord(edited);
    await store.close();
    store = open();
    final actual = (await store.listRecords()).single;
    expect(actual.id, original.id);
    expect(actual.createdAt, original.createdAt);
    expect(actual.localDate, '2026-01-02');
    expect(actual.kind, RecordKind.wish);
    expect(actual.isPrivate, isTrue);
    expect(actual.title, 'edited');
    expect(actual.details['category'], '旅行');
    await store.deleteRecord(actual.id);
    await store.close();
    store = open();
    expect(await store.listRecords(), isEmpty);
    expect(await store.readSetting('theme'), 'dark');
  });
}
