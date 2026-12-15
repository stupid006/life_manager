import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app.dart';
import 'package:life_manager/data/record_backup.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:life_manager/domain/workout_summary.dart';
import 'package:life_manager/features/home/home_page.dart';
import 'package:life_manager/features/wishes/wishes_page.dart';
import 'package:life_manager/features/workouts/workouts_page.dart';

import 'app_test.dart' show MemoryStore, FakeDeviceAuth, TestReminders;

LifeRecord wish(String title, {String category = '生活', bool private = false}) =>
    LifeRecord.create(id: title, kind: RecordKind.wish, date: DateTime.now(),
      title: title, note: '备注 $title', private: private, details: {'category': category});

LifeRecord workout(String id, String title, {DateTime? date,
    bool private = false, Map<String, Object?> details = const {}}) =>
    LifeRecord.create(id: id, kind: RecordKind.workout, date: date ?? DateTime.now(),
      title: title, note: '训练感受', private: private, details: details);

Future<void> openModule(WidgetTester tester, String name) async {
  final shortcut = find.descendant(of: find.byType(HomePage), matching: find.text(name));
  await tester.scrollUntilVisible(shortcut, 150,
    scrollable: find.descendant(of: find.byType(HomePage), matching: find.byType(Scrollable)).first);
  await tester.tap(shortcut);
  await tester.pumpAndSettle();
}

Future<void> revealIn(WidgetTester tester, Type page, Finder target) async {
  await tester.scrollUntilVisible(target, 120,
    scrollable: find.descendant(of: find.byType(page), matching: find.byType(Scrollable)).first);
  await tester.pumpAndSettle();
}

Future<void> chooseWish(WidgetTester tester, String id, WishStatus status) async {
  final menu = find.byKey(ValueKey('wish-status-$id'));
  await revealIn(tester, WishesPage, menu);
  await tester.tap(menu);
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(SimpleDialogOption, status.label));
}

class WishStore extends MemoryStore {
  bool fail = false;
  Completer<void>? gate;
  int writes = 0;
  @override
  Future<void> updateRecord(LifeRecord record) async {
    writes++;
    if (gate != null) await gate!.future;
    if (fail) throw StateError('synthetic write error');
    await super.updateRecord(record);
  }
}

void main() {
  test('legacy wishes transition without changing identity, date or creation time', () {
    final original = wish('想去旅行', category: '旅行');
    expect(original.wishStatus, WishStatus.wishlist);
    final active = original.setWishStatus(WishStatus.active);
    final fulfilled = active.setWishStatus(WishStatus.fulfilled, at: DateTime.utc(2026, 12, 15, 3));
    expect(fulfilled.details['fulfilled_at'], '2026-12-15T03:00:00.000Z');
    expect(fulfilled.id, original.id);
    expect(fulfilled.createdAt, original.createdAt);
    expect(fulfilled.occurredAt, original.occurredAt);
    expect(fulfilled.localDate, original.localDate);
    expect(fulfilled.setWishStatus(WishStatus.fulfilled), same(fulfilled));
    final edited = fulfilled.edit(kind: RecordKind.wish, date: DateTime.now(),
      title: 'edited', note: 'notes', private: true, details: {'category': '其他'});
    expect(edited.wishStatus, WishStatus.fulfilled);
    expect(edited.details['fulfilled_at'], fulfilled.details['fulfilled_at']);
    final reopened = edited.setWishStatus(WishStatus.wishlist);
    expect(reopened.details.containsKey('fulfilled_at'), isFalse);
    expect(reopened.isPrivate, isTrue);
    final converted = fulfilled.edit(kind: RecordKind.diary, date: DateTime.now(),
      title: 'diary', note: '', private: false);
    expect(converted.details, isEmpty);
    expect(() => converted.setWishStatus(WishStatus.active), throwsStateError);
  });

  test('backup preserves new wish status, accepts v4 legacy, rejects invalid status', () {
    final records = [wish('old'), wish('done').setWishStatus(WishStatus.fulfilled)];
    final restored = RecordBackup.decode(RecordBackup.encode(records));
    expect(restored.first.wishStatus, WishStatus.wishlist);
    expect(restored.last.toMap(), records.last.toMap());
    final data = jsonDecode(RecordBackup.encode([records.first])) as Map;
    for (final details in ['{"wish_status":"invalid"}', '{"fulfilled_at":123}']) {
      (data['records'] as List).first['details'] = details;
      expect(() => RecordBackup.decode(jsonEncode(data)), throwsFormatException);
    }
  });

  test('workout totals exclude private, incomplete and zero-rep records', () {
    final summary = WorkoutSummary([
      workout('a', 'Bench Press', details: {'weight_grams': 42500, 'sets': 4, 'reps': 10}),
      workout('b', ' bench   press ', details: {'weight_grams': 0, 'sets': 2, 'reps': 8}),
      workout('c', '跑步'),
      workout('d', '无效', details: {'weight_grams': 20000, 'sets': 0, 'reps': 10}),
      workout('e', '私密动作', private: true, details: {'weight_grams': 90000, 'sets': 10, 'reps': 10}),
      wish('not workout'),
    ]);
    expect(summary.records.length, 4);
    expect(summary.days, 1);
    expect(summary.measured.length, 2);
    expect(summary.sets, 6);
    expect(summary.volumeGrams, 1700000);
    expect(summary.exercises['Bench Press']!.records.length, 2);
    expect(WorkoutSummary.kilograms(1700000), '1700');
    expect(WorkoutSummary.kilograms(42505), '42.505');
  });

  testWidgets('wish status, filters, edit and reload preserve data and hide private wishes', (tester) async {
    final store = MemoryStore()..records.addAll([
      wish('去海边', category: '旅行'), wish('学画画', category: '成长'), wish('秘密愿望', private: true),
    ]);
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await openModule(tester, '愿望');
    expect(find.text('想做 2'), findsOneWidget);
    expect(find.text('秘密愿望'), findsNothing);
    await chooseWish(tester, '去海边', WishStatus.fulfilled);
    await tester.pumpAndSettle();
    expect(store.records.first.wishStatus, WishStatus.fulfilled);
    await tester.ensureVisible(find.byKey(const ValueKey('wish-filter-fulfilled')));
    await tester.tap(find.byKey(const ValueKey('wish-filter-fulfilled')));
    await tester.pumpAndSettle();
    await revealIn(tester, WishesPage, find.text('去海边'));
    expect(find.text('学画画'), findsNothing);
    await tester.tap(find.text('去海边'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('record-title')), '去海边散步');
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(store.records.first.wishStatus, WishStatus.fulfilled);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await openModule(tester, '愿望');
    expect(find.text('已实现 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '备注 去海边');
    await tester.pumpAndSettle();
    await revealIn(tester, WishesPage, find.text('去海边散步'));
    expect(find.text('学画画'), findsNothing);
    await chooseWish(tester, '去海边', WishStatus.active);
    await tester.pumpAndSettle();
    expect(store.records.first.wishStatus, WishStatus.active);
    expect(store.records.first.details.containsKey('fulfilled_at'), isFalse);
  });

  testWidgets('wish save failure preserves state and in-flight save disables menu', (tester) async {
    final store = WishStore()..records.add(wish('状态保存'));
    store.fail = true;
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await openModule(tester, '愿望');
    await chooseWish(tester, '状态保存', WishStatus.active);
    await tester.pumpAndSettle();
    expect(store.records.single.wishStatus, WishStatus.wishlist);
    expect(find.text('状态保存失败，愿望保持原状，请重试。'), findsOneWidget);
    store.fail = false;
    store.gate = Completer<void>();
    await chooseWish(tester, '状态保存', WishStatus.active);
    await tester.pump();
    expect(find.byKey(const ValueKey('wish-status-状态保存')), findsNothing);
    expect(store.writes, 2);
    store.gate!.complete();
    await tester.pumpAndSettle();
    expect(store.records.single.wishStatus, WishStatus.active);
  });

  testWidgets('workout monthly summary, exercise filter, previous month and add flow', (tester) async {
    final now = DateTime.now();
    final store = MemoryStore()..records.addAll([
      workout('a', '卧推', details: {'weight_grams': 40000, 'sets': 3, 'reps': 10}),
      workout('b', '跑步'),
      workout('c', '上月深蹲', date: DateTime(now.year, now.month - 1, 1)),
      workout('d', '隐藏动作', private: true),
    ]);
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await openModule(tester, '训练');
    expect(find.text('2 条训练记录 · 1 天'), findsOneWidget);
    expect(find.text('训练量 1200 kg·次'), findsOneWidget);
    expect(find.text('隐藏动作'), findsNothing);
    await revealIn(tester, WorkoutsPage, find.widgetWithText(ChoiceChip, '卧推（1）'));
    await tester.tap(find.widgetWithText(ChoiceChip, '卧推（1）'));
    await tester.pumpAndSettle();
    await revealIn(tester, WorkoutsPage, find.text('卧推'));
    expect(find.text('跑步'), findsNothing);
    await tester.scrollUntilVisible(find.byTooltip('上个月'), -200,
      scrollable: find.descendant(of: find.byType(WorkoutsPage), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上个月'));
    await tester.pumpAndSettle();
    expect(find.text('1 条训练记录 · 1 天'), findsOneWidget);
    await revealIn(tester, WorkoutsPage, find.text('上月深蹲'));
    await tester.scrollUntilVisible(find.text('本月'), -200,
      scrollable: find.descendant(of: find.byType(WorkoutsPage), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('本月'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记录训练'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('record-title')), '散步');
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(find.text('训练回顾'), findsOneWidget);
    expect(find.text('3 条训练记录 · 1 天'), findsOneWidget);
  });

  testWidgets('private wish state picker is closed when authentication session locks', (tester) async {
    final store = MemoryStore()..records.add(wish('私密期待', private: true));
    final auth = FakeDeviceAuth()..allowed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store, deviceAuth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('私密空间'));
    await tester.tap(find.text('私密空间'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('私密期待'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('更改愿望状态'));
    await tester.pumpAndSettle();
    expect(find.text('愿望状态'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(find.text('愿望状态'), findsNothing);
    expect(find.text('私密期待'), findsNothing);
    expect(store.records.single.wishStatus, WishStatus.wishlist);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('collection screens support narrow dark layout and larger text', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = MemoryStore();
    store.settings['theme'] = 'dark';
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await openModule(tester, '愿望');
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('返回首页'));
    await tester.pumpAndSettle();
    await openModule(tester, '训练');
    expect(tester.takeException(), isNull);
  });
}
