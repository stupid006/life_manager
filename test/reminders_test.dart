import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app.dart';
import 'package:life_manager/data/record_backup.dart';
import 'package:life_manager/data/sqlite_store.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:life_manager/domain/task_schedule.dart';
import 'package:life_manager/features/record/record_sheet.dart';
import 'package:life_manager/features/reminders/reminder_service.dart';
import 'package:life_manager/features/home/home_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_test.dart' show MemoryStore;

LifeRecord task(String id, {DateTime? date, Map<String, Object?> details = const {}, bool private = false}) =>
  LifeRecord.create(id: id, kind: RecordKind.task, date: date ?? DateTime(2027, 1, 31),
    title: id, note: '保留说明', private: private, details: details);

class FakeReminders implements ReminderService {
  bool allowed = true;
  bool fail = false;
  int requests = 0;
  int settings = 0;
  List<Map<String, Object>> entries = [];
  @override
  Future<bool> sync(List<LifeRecord> records) async {
    if (fail) throw StateError('Device failure');
    entries = reminderEntries(records);
    return allowed;
  }
  @override
  Future<bool> requestPermission() async { requests++; return allowed; }
  @override
  Future<void> openSettings() async { settings++; }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('legacy defaults, explicit disabled reminders, private payload contains no text', () {
    final legacy = task('legacy');
    expect(legacy.repeat, TaskRepeat.none);
    expect(legacy.reminderMinute, isNull);
    final enabled = task('enabled', details: {'reminder_minute': 0}, private: true);
    expect(reminderEntries([legacy, enabled, enabled.setTaskCompleted(true)]), [
      {'id': 'enabled', 'date': '2027-01-31', 'minute': 0},
    ]);
    expect(jsonEncode(reminderEntries([enabled])), isNot(contains('保留说明')));
    expect(enabled.reminderLabel, '提醒 00:00');
  });

  test('repeat daily and weekly skip missed occurrences without backlog', () {
    final daily = task('daily', date: DateTime(2026, 12, 1), details: {'repeat': 'daily'});
    final change = daily.completeOccurrence(at: DateTime(2026, 12, 15, 23));
    expect(change.completed.isTaskCompleted, isTrue);
    expect(change.next!.localDate, '2026-12-16');
    expect(change.next!.reminderMinute, isNull);
    final weekly = task('weekly', date: DateTime(2026, 12, 1), details: {'repeat': 'weekly', 'reminder_minute': 630});
    expect(weekly.completeOccurrence(at: DateTime(2026, 12, 15)).next!.localDate, '2026-12-22');
    final early = weekly.completeOccurrence(at: DateTime(2026, 11, 30));
    expect(early.next!.localDate, '2026-12-08');
    expect(early.next!.reminderMinute, 630);
  });

  test('monthly recurrence preserves anchor through February and leap years', () {
    final jan = task('monthly', details: {'repeat': 'monthly'}, private: true);
    final feb = jan.completeOccurrence(at: DateTime(2027, 1, 31)).next!;
    expect(feb.localDate, '2027-02-28');
    final march = feb.completeOccurrence(at: DateTime(2027, 2, 28)).next!;
    expect(march.localDate, '2027-03-31');
    expect(march.isPrivate, isTrue);
    expect(march.note, jan.note);
    final leap = task('leap', date: DateTime(2028, 1, 31), details: {'repeat': 'monthly'});
    expect(leap.completeOccurrence(at: DateTime(2028, 1, 31)).next!.localDate, '2028-02-29');
  });

  test('completion retry and restore cannot duplicate an already generated successor', () {
    final original = task('repeat', details: {'repeat': 'daily'});
    final result = original.completeOccurrence(at: DateTime(2027, 1, 31));
    expect(original.completeOccurrence(at: DateTime(2027, 1, 31)).next!.id, result.next!.id);
    expect(result.completed.completeOccurrence().next, isNull);
    final restored = result.completed.setTaskCompleted(false);
    expect(restored.completeOccurrence().next, isNull);
    final edited = restored.edit(kind: RecordKind.task, date: DateTime(2027, 1, 31),
      title: 'changed', note: '', private: false, details: {'repeat': 'weekly'});
    expect(edited.details['next_id'], result.next!.id);
    final diary = edited.edit(kind: RecordKind.diary, date: DateTime(2027, 1, 31),
      title: 'diary', note: '', private: false);
    expect(diary.details, isEmpty);
  });

  test('end of supported date range completes without generating invalid next date', () {
    final r = task('end', date: DateTime(2100, 12, 31), details: {'repeat': 'daily'});
    final change = r.completeOccurrence(at: DateTime(2100, 12, 31));
    expect(change.completed.isTaskCompleted, isTrue);
    expect(change.next, isNull);
  });

  test('backup round trips reminder settings and rejects malformed schedules atomically', () {
    final r = task('backup', details: {'repeat': 'monthly', 'repeat_day': 31, 'reminder_minute': 1439});
    expect(RecordBackup.decode(RecordBackup.encode([r])).single.details, r.details);
    for (final invalid in [{'reminder_minute': 1440}, {'reminder_minute': -1},
      {'reminder_minute': '9:00'}, {'repeat': 'hourly'}, {'repeat_day': 0}, {'next_id': 1}]) {
      expect(() => RecordBackup.decode(RecordBackup.encode([task('bad', details: invalid)])), throwsFormatException);
    }
  });

  test('SQLite completion and successor are atomic and survive reopening', () async {
    final dir = await Directory.systemTemp.createTemp('repeat_');
    final path = '${dir.path}/test.db';
    final store = SqliteStore(factory: databaseFactoryFfi, databasePath: path);
    addTearDown(() async { await store.close(); await dir.delete(recursive: true); });
    final r = task('atomic', details: {'repeat': 'daily', 'reminder_minute': 600});
    await store.saveRecord(r);
    await store.writeSetting('theme', 'dark');
    final change = r.completeOccurrence(at: DateTime(2027, 1, 31));
    final db = await databaseFactoryFfi.openDatabase(path);
    await db.execute("CREATE TRIGGER reject_next BEFORE INSERT ON records BEGIN SELECT RAISE(ABORT, 'synthetic'); END");
    await expectLater(store.completeTask(change.completed, change.next!), throwsA(isA<DatabaseException>()));
    expect((await store.listRecords()).single.isTaskCompleted, isFalse);
    await db.execute('DROP TRIGGER reject_next');
    await store.completeTask(change.completed, change.next!);
    await store.close();
    final all = await store.listRecords();
    expect(all.length, 2);
    expect(all.singleWhere((e) => e.id == r.id).isTaskCompleted, isTrue);
    expect(all.singleWhere((e) => e.id == change.next!.id).reminderMinute, 600);
    expect(await store.readSetting('theme'), 'dark');
  });

  test('Android channel sends replacement list and propagates platform failure', () async {
    final calls = <MethodCall>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AndroidReminderService.channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(AndroidReminderService.channel, null));
    final service = AndroidReminderService();
    await service.sync([task('id', details: {'reminder_minute': 540})]);
    await service.sync([]);
    expect((calls.first.arguments as Map)['entries'], hasLength(1));
    expect((calls.last.arguments as Map)['entries'], isEmpty);
    expect(calls.any((c) => c.method == 'requestPermission'), isFalse);
    messenger.setMockMethodCallHandler(AndroidReminderService.channel, (_) async {
      throw PlatformException(code: 'failure');
    });
    await expectLater(service.sync([]), throwsA(isA<PlatformException>()));
  });

  testWidgets('new task defaults to no reminders, repeating without notifications saves', (tester) async {
    LifeRecord? saved;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: TextButton(onPressed: () => showRecordEditor(context,
        initialKind: RecordKind.task, initialDate: DateTime(2027, 1, 31),
        onSave: (r) async { saved = r; }), child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('record-title')), '不打扰计划');
    await tester.ensureVisible(find.text('每天'));
    await tester.tap(find.text('每天'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('task-reminder'))).value, isFalse);
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(saved!.repeat, TaskRepeat.daily);
    expect(saved!.reminderMinute, isNull);
  });

  testWidgets('past reminder cannot save; disabling it preserves the plan', (tester) async {
    LifeRecord? saved;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
      Scaffold(body: TextButton(onPressed: () => showRecordEditor(context,
        initialKind: RecordKind.task, initialDate: DateTime(2020, 1, 1),
        onSave: (r) async { saved = r; }), child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('record-title')), '过去的计划');
    await tester.ensureVisible(find.byKey(const ValueKey('task-reminder')));
    await tester.tap(find.byKey(const ValueKey('task-reminder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.textContaining('提醒时间已经过去'), findsWidgets);
    await tester.ensureVisible(find.byKey(const ValueKey('task-reminder')));
    await tester.tap(find.byKey(const ValueKey('task-reminder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(saved!.reminderMinute, isNull);
  });

  testWidgets('load never requests permission and completion replaces reminder with next occurrence', (tester) async {
    final store = MemoryStore();
    final reminders = FakeReminders();
    final today = DateTime.now();
    final r = task('repeat-app', date: today, details: {'repeat': 'daily', 'reminder_minute': 600});
    store.records.add(r);
    await tester.pumpWidget(LifeManagerApp(store: store, reminders: reminders));
    await tester.pumpAndSettle();
    expect(reminders.requests, 0);
    expect(reminders.entries.single['id'], r.id);
    await tester.scrollUntilVisible(find.byKey(ValueKey('task-check-${r.id}')), 150,
      scrollable: find.descendant(of: find.byType(HomePage), matching: find.byType(Scrollable)).first);
    await tester.tap(find.byKey(ValueKey('task-check-${r.id}')));
    await tester.pumpAndSettle();
    expect(store.records.length, 2);
    expect(store.records.firstWhere((e) => e.id == r.id).isTaskCompleted, isTrue);
    expect(reminders.entries.single['id'], isNot(r.id));
  });

  testWidgets('denied notification permission does not prevent saving and status stays visible', (tester) async {
    final store = MemoryStore();
    final reminders = FakeReminders()..allowed = false;
    await tester.pumpWidget(LifeManagerApp(store: store, reminders: reminders));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('计划'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('record-title')), 'permission');
    // Use date picker through a seeded editor in the integration route to avoid
    // time-of-day dependent validation; the next minute today is not guaranteed.
    await tester.tap(find.byTooltip('修改日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next month').evaluate().isNotEmpty
      ? find.byTooltip('Next month') : find.byTooltip('下个月'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15').last);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('task-reminder')));
    await tester.tap(find.byKey(const ValueKey('task-reminder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(store.records.single.reminderMinute, 540);
    expect(reminders.requests, 1);
    expect(find.textContaining('计划已保存，系统通知未开启'), findsOneWidget);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('计划提醒'), 180);
    expect(find.textContaining('系统通知未开启 · 点此设置'), findsOneWidget);
  });

  testWidgets('switching reminder off and deleting enabled task both replace Android schedule', (tester) async {
    final store = MemoryStore();
    final reminders = FakeReminders();
    store.records.add(task('cancel-me', date: DateTime.now().add(const Duration(days: 2)),
      details: {'reminder_minute': 540}));
    await tester.pumpWidget(LifeManagerApp(store: store, reminders: reminders));
    await tester.pumpAndSettle();
    Future<void> detail() async {
      await tester.scrollUntilVisible(find.text('cancel-me'), 150,
        scrollable: find.descendant(of: find.byType(HomePage), matching: find.byType(Scrollable)).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('cancel-me'));
      await tester.pumpAndSettle();
    }
    await detail();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('task-reminder')));
    await tester.tap(find.byKey(const ValueKey('task-reminder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(store.records.single.reminderMinute, isNull);
    expect(reminders.entries, isEmpty);
    expect(reminders.requests, 0);
    await detail();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('task-reminder')));
    await tester.tap(find.byKey(const ValueKey('task-reminder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(reminders.entries, hasLength(1));
    expect(reminders.requests, 1);
    await detail();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(store.records, isEmpty);
    expect(reminders.entries, isEmpty);
  });

  testWidgets('sync failure does not roll back records and retry restores scheduling', (tester) async {
    final store = MemoryStore();
    final reminders = FakeReminders()..fail = true;
    store.records.add(task('retry', details: {'reminder_minute': 540}));
    await tester.pumpWidget(LifeManagerApp(store: store, reminders: reminders));
    await tester.pumpAndSettle();
    expect(store.records, hasLength(1));
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('计划提醒'), 180);
    await tester.pumpAndSettle();
    expect(find.text('提醒同步失败，点此重试'), findsOneWidget);
    reminders.fail = false;
    await tester.tap(find.text('计划提醒'));
    await tester.pumpAndSettle();
    expect(reminders.entries, hasLength(1));
    expect(find.text('通知已允许 · 每条计划单独设置，默认不提醒'), findsOneWidget);
    expect(reminders.requests, 0);
  });

}
