import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/record_backup.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:life_manager/features/backup/backup_files.dart';
import 'package:life_manager/features/backup/backup_page.dart';

import 'app_test.dart' show MemoryStore, FakeDeviceAuth, sample;

class FakeFiles implements BackupFiles {
  String? saved;
  String? incoming;
  int calls = 0;
  @override
  Future<bool> save(String text) async { calls++; saved = text; return true; }
  @override
  Future<String?> pick() async { calls++; return incoming; }
}

void main() {
  test('backup round trip includes privacy and completed tasks', () {
    final records = [sample(RecordKind.diary, 'private', private: true),
      sample(RecordKind.task, 'completed').setTaskCompleted(true)];
    final restored = RecordBackup.decode(RecordBackup.encode(records));
    expect(restored.map((r) => r.toMap()), records.map((r) => r.toMap()));
  });

  test('backup validation rejects malformed, duplicate and future schema records', () {
    final record = sample(RecordKind.task, 'task');
    final data = jsonDecode(RecordBackup.encode([record])) as Map<String, dynamic>;
    data['version'] = 2;
    expect(() => RecordBackup.decode(jsonEncode(data)), throwsFormatException);
    data['version'] = 1;
    data['records'] = [record.toMap(), record.toMap()];
    expect(() => RecordBackup.decode(jsonEncode(data)), throwsFormatException);
    for (final invalid in [
      {...record.toMap(), 'local_date': '2026-02-31'},
      {...record.toMap(), 'privacy': 'invalid'},
      {...record.toMap(), 'details': '{"priority":3}'},
      {...record.toMap(), 'details': '{"completed_at":true}'},
      {...record.toMap(), 'timezone': '9999'},
    ]) {
      data['records'] = [invalid];
      expect(() => RecordBackup.decode(jsonEncode(data)), throwsFormatException);
    }
    expect(() => RecordBackup.decode('not json'), throwsFormatException);
  });

  testWidgets('export denied before file access, then requires plaintext confirmation', (tester) async {
    final store = MemoryStore()..records.add(sample(RecordKind.diary, 'private', private: true));
    final auth = FakeDeviceAuth();
    final files = FakeFiles();
    await tester.pumpWidget(MaterialApp(home: BackupPage(store: store,
      auth: auth, files: files, onImported: () async {})));
    await tester.tap(find.text('导出备份'));
    await tester.pumpAndSettle();
    expect(files.calls, 0);
    auth.allowed = true;
    await tester.tap(find.text('导出备份'));
    // The busy indicator intentionally animates while the confirmation is open.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(files.calls, 0);
    expect(find.text('导出全部记录？'), findsOneWidget);
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(RecordBackup.decode(files.saved!).single.isPrivate, isTrue);
    expect(find.text('备份文件已保存。'), findsOneWidget);
  });

  testWidgets('import validates before confirmation, cancel leaves records alone', (tester) async {
    final store = MemoryStore()..records.add(sample(RecordKind.diary, 'existing'));
    final auth = FakeDeviceAuth()..allowed = true;
    final files = FakeFiles()..incoming = 'bad json';
    var reloads = 0;
    await tester.pumpWidget(MaterialApp(home: BackupPage(store: store,
      auth: auth, files: files, onImported: () async { reloads++; })));
    await tester.tap(find.text('从文件恢复'));
    await tester.pumpAndSettle();
    expect(find.textContaining('文件校验失败'), findsOneWidget);
    expect(store.records, hasLength(1));
    files.incoming = RecordBackup.encode([
      sample(RecordKind.diary, 'existing'), sample(RecordKind.diary, 'new'),
    ]);
    await tester.tap(find.text('从文件恢复'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(store.records, hasLength(1));
    await tester.tap(find.text('从文件恢复'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('继续'));
    await tester.pumpAndSettle();
    expect(store.records, hasLength(2));
    expect(reloads, 1);
    expect(find.text('已导入 1 条，跳过 1 条已有记录。'), findsOneWidget);
  });
}
