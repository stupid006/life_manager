import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:life_manager/domain/task_queries.dart';
import 'package:life_manager/features/calendar/calendar_page.dart';
import 'package:life_manager/features/record/record_sheet.dart';
import 'package:life_manager/features/tasks/tasks_page.dart';

import 'app_test.dart' show MemoryStore, FakeDeviceAuth, TestReminders;

LifeRecord task(String id, {int days = 0, bool private = false,
    bool important = false}) => LifeRecord.create(
  id: id, kind: RecordKind.task,
  date: DateTime.now().add(Duration(days: days)),
  title: id, note: '备注 $id', private: private,
  details: {'priority': important ? '重要' : '普通'},
);

class ControlledStore extends MemoryStore {
  bool fail = false;
  Completer<void>? gate;
  int writes = 0;

  @override
  Future<void> updateRecord(LifeRecord record) async {
    writes++;
    if (gate != null) await gate!.future;
    if (fail) throw StateError('synthetic write failure');
    await super.updateRecord(record);
  }
}

Future<void> openTasks(WidgetTester tester) async {
  await tester.tap(find.text('查看全部计划'));
  await tester.pumpAndSettle();
}

Future<void> reveal(WidgetTester tester, Finder target, Type page) async {
  await tester.scrollUntilVisible(target, 120,
    scrollable: find.descendant(of: find.byType(page), matching: find.byType(Scrollable)).first);
  await tester.pumpAndSettle();
}

void main() {
  test('legacy tasks, completion, restoration and edits preserve identity', () {
    final original = task('task');
    expect(original.isTaskCompleted, isFalse);
    final stamp = DateTime.utc(2026, 12, 14, 9);
    final completed = original.setTaskCompleted(true, at: stamp);
    expect(completed.details['completed_at'], stamp.toIso8601String());
    expect(completed.updatedAt, stamp.toIso8601String());
    expect(completed.createdAt, original.createdAt);
    expect(completed.occurredAt, original.occurredAt);
    expect(completed.id, original.id);
    expect(completed.setTaskCompleted(true), same(completed));
    final edited = completed.edit(kind: RecordKind.task, date: DateTime(2026, 12, 20),
      title: 'changed', note: 'new note', private: true, details: {'priority': '重要'});
    expect(edited.isTaskCompleted, isTrue);
    expect(edited.details['priority'], '重要');
    final reopened = edited.setTaskCompleted(false);
    expect(reopened.isTaskCompleted, isFalse);
    expect(reopened.details.containsKey('completed_at'), isFalse);
    expect(reopened.isPrivate, isTrue);
    final diary = edited.edit(kind: RecordKind.diary, date: DateTime.now(),
      title: 'diary', note: '', private: false);
    expect(diary.details, isEmpty);
    expect(() => diary.setTaskCompleted(true), throwsStateError);
  });

  test('task query filters privacy before counting and sorts date then priority', () {
    final result = publicTasks([
      task('future', days: 1), task('normal'), task('important', important: true),
      task('past', days: -1), task('secret', private: true),
      LifeRecord.create(id: 'money', kind: RecordKind.finance, date: DateTime.now(),
        title: 'finance', note: '', private: false),
    ]);
    expect(result.map((r) => r.id), ['past', 'important', 'normal', 'future']);
  });

  testWidgets('complete, filter, search, restore and sync calendar after restart', (tester) async {
    final store = MemoryStore()..records.addAll([
      task('今天练习'), task('秘密计划', private: true), task('明天散步', days: 1),
    ]);
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    expect(find.text('今天还有 1 条待办'), findsOneWidget);
    await openTasks(tester);
    expect(find.text('2 条待办 · 0 条已完成'), findsOneWidget);
    expect(find.text('秘密计划'), findsNothing);
    await reveal(tester, find.byKey(const ValueKey('task-check-今天练习')), TasksPage);
    await tester.tap(find.byKey(const ValueKey('task-check-今天练习')));
    await tester.pumpAndSettle();
    expect(store.records.first.isTaskCompleted, isTrue);
    expect(find.text('今天练习'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('task-filter-completed')));
    await tester.tap(find.byKey(const ValueKey('task-filter-completed')));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('今天练习'), TasksPage);
    expect(find.text('今天练习'), findsOneWidget);
    await tester.tap(find.byTooltip('返回首页'));
    await tester.pumpAndSettle();
    expect(find.text('今天还有 1 条待办'), findsNothing);
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('今天练习'), CalendarPage);
    expect(find.textContaining('· 计划 · 已完成'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await openTasks(tester);
    expect(find.text('1 条待办 · 1 条已完成'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('task-filter-all')));
    await tester.enterText(find.byType(TextField), '备注 今天练习');
    await tester.pumpAndSettle();
    await reveal(tester, find.byKey(const ValueKey('task-check-今天练习')), TasksPage);
    expect(find.text('明天散步'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('task-check-今天练习')));
    await tester.pumpAndSettle();
    expect(store.records.first.isTaskCompleted, isFalse);
    expect(find.textContaining('· 待办'), findsOneWidget);
  });

  testWidgets('failed completion keeps original data and allows retry', (tester) async {
    final store = ControlledStore()..records.add(task('保存失败测试'));
    store.fail = true;
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await openTasks(tester);
    final check = find.byKey(const ValueKey('task-check-保存失败测试'));
    await reveal(tester, check, TasksPage);
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(store.records.single.isTaskCompleted, isFalse);
    expect(tester.widget<Checkbox>(check).value, isFalse);
    expect(find.text('状态保存失败，计划保持原状，请重试。'), findsOneWidget);
    store.fail = false;
    await tester.tap(check);
    await tester.pumpAndSettle();
    expect(store.records.single.isTaskCompleted, isTrue);
  });

  testWidgets('pending save disables duplicate completion writes', (tester) async {
    final store = ControlledStore()..records.add(task('慢速保存'));
    store.gate = Completer<void>();
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await openTasks(tester);
    final check = find.byKey(const ValueKey('task-check-慢速保存'));
    await reveal(tester, check, TasksPage);
    await tester.tap(check);
    await tester.pump();
    expect(find.byType(Checkbox), findsNothing);
    await tester.tap(find.text('慢速保存'));
    await tester.pump();
    expect(store.writes, 1);
    expect(store.records.single.isTaskCompleted, isFalse);
    store.gate!.complete();
    await tester.pumpAndSettle();
    expect(store.records.single.isTaskCompleted, isTrue);
  });

  testWidgets('editing completed task keeps completion and type change clears it', (tester) async {
    final original = task('编辑计划').setTaskCompleted(true);
    LifeRecord? saved;
    Future<void> openEditor() async {
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) =>
        Scaffold(body: TextButton(onPressed: () => showRecordEditor(context,
          existing: original, onSave: (record) async { saved = record; }),
          child: const Text('open'))))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }
    await openEditor();
    await tester.enterText(find.byKey(const ValueKey('record-title')), '修改事项');
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(saved!.isTaskCompleted, isTrue);
    expect(saved!.details['completed_at'], original.details['completed_at']);
    expect(saved!.title, '修改事项');
    await tester.pumpWidget(const SizedBox.shrink());
    await openEditor();
    await tester.tap(find.text('愿望'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(saved!.kind, RecordKind.wish);
    expect(saved!.details.containsKey('completed_at'), isFalse);
  });

  testWidgets('private task completion requires auth and relocks on background', (tester) async {
    final store = MemoryStore()..records.add(task('私密事项', private: true));
    final auth = FakeDeviceAuth()..allowed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store, deviceAuth: auth));
    await tester.pumpAndSettle();
    await openTasks(tester);
    expect(find.text('0 条待办 · 0 条已完成'), findsOneWidget);
    expect(find.text('私密事项'), findsNothing);
    await tester.tap(find.byTooltip('返回首页'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('私密空间'));
    await tester.tap(find.text('私密空间'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('私密事项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('标记完成'));
    await tester.pumpAndSettle();
    expect(auth.calls, 1);
    expect(store.records.single.isTaskCompleted, isTrue);
    await tester.tap(find.text('私密事项'));
    await tester.pumpAndSettle();
    expect(find.text('恢复待办'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(find.text('私密事项'), findsNothing);
    expect(find.text('恢复待办'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });
}
