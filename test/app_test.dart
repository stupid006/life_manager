import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app.dart';
import 'package:life_manager/features/reminders/reminder_service.dart';
import 'package:life_manager/data/record_store.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:life_manager/features/calendar/calendar_page.dart';
import 'package:life_manager/features/home/home_page.dart';
import 'package:life_manager/features/privacy/device_auth.dart';

// Widget tests inject platform adapters; the Android channel has its own tests.
class TestReminders implements ReminderService {
  @override
  Future<bool> sync(List<LifeRecord> records) async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> openSettings() async {}
}

class FakeDeviceAuth implements DeviceAuth {
  bool allowed = false;
  int calls = 0;
  @override
  Future<bool> authenticate() async {
    calls++;
    return allowed;
  }
}

class MemoryStore implements RecordStore {
  final records = <LifeRecord>[];
  final settings = <String, String>{};

  @override
  Future<List<LifeRecord>> listRecords() async => List.of(records);
  @override
  Future<void> saveRecord(LifeRecord record) async => records.add(record);
  @override
  Future<void> updateRecord(LifeRecord record) async {
    final index = records.indexWhere((item) => item.id == record.id);
    records[index] = record;
  }
  @override
  Future<void> completeTask(LifeRecord completed, LifeRecord next) async {
    if (records.any((r) => r.id == next.id)) throw StateError('Duplicate');
    await updateRecord(completed);
    records.add(next);
  }
  @override
  Future<void> deleteRecord(String id) async {
    records.removeWhere((item) => item.id == id);
  }
  @override
  Future<int> importRecords(List<LifeRecord> incoming) async {
    var added = 0;
    for (final record in incoming) {
      if (records.any((item) => item.id == record.id)) continue;
      records.add(record);
      added++;
    }
    return added;
  }
  @override
  Future<String?> readSetting(String key) async => settings[key];
  @override
  Future<void> writeSetting(String key, String value) async {
    settings[key] = value;
  }
}

LifeRecord sample(RecordKind kind, String title, {bool private = false}) =>
    LifeRecord.create(id: title, kind: kind, date: DateTime.now(),
        title: title, note: 'test', private: private);

void main() {
  testWidgets('five destinations, home privacy and record action', (tester) async {
    final store = MemoryStore();
    store.records.addAll([
      sample(RecordKind.diary, '普通日记'),
      sample(RecordKind.finance, '测试金额 123456'),
      sample(RecordKind.diary, '私密标题', private: true),
    ]);
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await tester.scrollUntilVisible(find.text('普通日记'), 150,
      scrollable: find.descendant(of: find.byType(HomePage), matching: find.byType(Scrollable)).first);
    expect(find.text('普通日记'), findsOneWidget);
    expect(find.text('测试金额 123456'), findsNothing);
    expect(find.text('私密标题'), findsNothing);
    await tester.tap(find.text('日历'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('上个月'), findsOneWidget);
    await tester.tap(find.text('记录'));
    await tester.pumpAndSettle();
    expect(find.text('记录生活'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byKey(const ValueKey('record-title')), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '平静'));
    await tester.enterText(find.byKey(const ValueKey('record-note')), '新增测试记录');
    await tester.ensureVisible(find.text('保存记录'));
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(store.records.last.title, '新增测试记录');
    expect(store.records.last.note, '新增测试记录');
    expect(store.records.last.details['mood'], '平静');
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byTooltip('上个月'), findsOneWidget);
    // Calendar uses a lazy ListView; scroll to the selected day's records.
    await tester.scrollUntilVisible(
      find.text('新增测试记录'),
      180,
      scrollable: find.descendant(
        of: find.byType(CalendarPage),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('新增测试记录'), findsOneWidget);
    await tester.tap(find.text('回顾'));
    await tester.pumpAndSettle();
    expect(find.text('历史记录'), findsOneWidget);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(find.text('我的生活空间'), findsOneWidget);
  });

  testWidgets('theme can switch and reload from stored preference', (tester) async {
    final store = MemoryStore();
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跟随系统'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色').last);
    await tester.pumpAndSettle();
    expect(store.settings['theme'], 'dark');
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);
  });

  testWidgets('edit keeps identity and delete requires confirmation', (tester) async {
    final store = MemoryStore();
    store.records.add(sample(RecordKind.diary, '原始标题'));
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('原始标题'), 150,
      scrollable: find.descendant(of: find.byType(HomePage), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('原始标题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('record-title')), '修改标题');
    await tester.ensureVisible(find.text('保存记录'));
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(store.records.single.id, '原始标题');
    expect(store.records.single.title, '修改标题');
    expect(find.text('修改标题'), findsOneWidget);
    await tester.ensureVisible(find.text('修改标题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('修改标题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(store.records, hasLength(1));
    await tester.ensureVisible(find.text('修改标题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('修改标题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(store.records, isEmpty);
    expect(find.text('修改标题'), findsNothing);
  });

  testWidgets('private space denies access and locks on background', (tester) async {
    final auth = FakeDeviceAuth();
    final store = MemoryStore();
    store.records.add(sample(RecordKind.diary, '秘密内容', private: true));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store, deviceAuth: auth));
    await tester.pumpAndSettle();
    expect(find.text('秘密内容'), findsNothing);
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('私密空间'));
    await tester.tap(find.text('私密空间'));
    await tester.pumpAndSettle();
    expect(auth.calls, 1);
    expect(find.text('秘密内容'), findsNothing);
    auth.allowed = true;
    await tester.tap(find.text('私密空间'));
    await tester.pumpAndSettle();
    expect(find.text('秘密内容'), findsOneWidget);
    await tester.tap(find.text('秘密内容'));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('秘密内容'), findsNothing);
    expect(find.text('编辑'), findsNothing);
    expect(find.text('我的生活空间'), findsOneWidget);
    await tester.ensureVisible(find.text('私密空间'));
    await tester.tap(find.text('私密空间'));
    await tester.pumpAndSettle();
    expect(auth.calls, 3);
    expect(find.text('秘密内容'), findsOneWidget);
    await tester.tap(find.byTooltip('锁定私密空间'));
    await tester.pumpAndSettle();
    expect(find.text('秘密内容'), findsNothing);
  });

  testWidgets('workout editor persists structured values', (tester) async {
    final store = MemoryStore();
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('训练'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('record-title')), '卧推');
    await tester.enterText(find.byKey(const ValueKey('weight')), '42.5');
    await tester.enterText(find.byKey(const ValueKey('sets')), '4');
    await tester.enterText(find.byKey(const ValueKey('reps')), '10');
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(store.records.single.details, {'weight_grams': 42500, 'sets': 4, 'reps': 10});
  });

  testWidgets('closing dirty editor asks before discarding', (tester) async {
    final store = MemoryStore();
    await tester.pumpWidget(LifeManagerApp(reminders: TestReminders(), store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记录'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('record-note')), '未保存');
    await tester.tap(find.byTooltip('关闭记录'));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的记录？'), findsOneWidget);
    await tester.tap(find.text('继续记录'));
    await tester.pumpAndSettle();
    expect(find.text('未保存'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭记录'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    expect(store.records, isEmpty);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  test('record serialization preserves local date and privacy', () {
    final record = sample(RecordKind.diary, 'example', private: true);
    final restored = LifeRecord.fromMap(record.toMap());
    expect(restored.localDate, record.localDate);
    expect(restored.isPrivate, isTrue);
    expect(restored.id, record.id);
  });
}
