import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/sqlite_store.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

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
      title: 'edited', note: 'note', private: true,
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
    await store.deleteRecord(actual.id);
    await store.close();
    store = open();
    expect(await store.listRecords(), isEmpty);
    expect(await store.readSetting('theme'), 'dark');
  });
}
