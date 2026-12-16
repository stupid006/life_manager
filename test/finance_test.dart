import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/app.dart';
import 'package:life_manager/data/record_backup.dart';
import 'package:life_manager/data/finance_store.dart';
import 'package:life_manager/data/sqlite_store.dart';
import 'package:life_manager/domain/finance.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:life_manager/features/finance/finance_editor.dart';
import 'package:life_manager/features/finance/finance_page.dart';
import 'package:life_manager/features/backup/backup_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_test.dart' show TestReminders, MemoryStore, FakeDeviceAuth;
import 'backup_test.dart' show FakeFiles;

MoneyAccount account(String id, {int balance = 10000, bool archived = false, String date = '2020-01-01'}) =>
  MoneyAccount(id: id, name: id, openingDate: date, openingMinor: balance, archived: archived);
MoneyEntry entry(String id, {MoneyDirection direction = MoneyDirection.expense,
  String from = 'A', String? to, int amount = 100, String date = '2020-01-02'}) =>
  MoneyEntry(id: id, direction: direction, accountId: from, destinationId: to,
    amountMinor: amount, localDate: date, category: direction.categories.first,
    note: id, createdAt: '2020-01-02T00:00:00Z', updatedAt: '2020-01-02T00:00:00Z');
BalanceSnapshot snapshot(String id, {String accountId = 'A', int balance = 12345, String date = '2020-01-02'}) =>
  BalanceSnapshot(id: id, accountId: accountId, localDate: date, balanceMinor: balance,
    note: id, createdAt: '2020-01-02T00:00:00Z', updatedAt: '2020-01-02T00:00:00Z');

Future<({SqliteStore store, String path})> database() async {
  final dir = await Directory.systemTemp.createTemp('finance_');
  final path = '${dir.path}/test.db';
  final store = SqliteStore(factory: databaseFactoryFfi, databasePath: path);
  addTearDown(() async { await store.close(); await dir.delete(recursive: true); });
  return (store: store, path: path);
}

class MemoryFinanceStore extends MemoryStore implements FinanceStore {
  FinanceData data = const FinanceData();
  bool fail = false;
  void put(FinanceData value) {
    if (fail) throw StateError('Synthetic failure');
    value.validate(); data = value;
  }
  @override
  Future<FinanceData> readFinance() async => data;
  @override
  Future<void> saveAccount(MoneyAccount a) async => put(FinanceData(
    accounts: [...data.accounts.where((r) => r.id != a.id), a], entries: data.entries, snapshots: data.snapshots, budgets: data.budgets));
  @override
  Future<void> saveMoneyEntry(MoneyEntry e) async => put(FinanceData(
    accounts: data.accounts, entries: [...data.entries.where((r) => r.id != e.id), e], snapshots: data.snapshots, budgets: data.budgets));
  @override
  Future<void> saveSnapshot(BalanceSnapshot s) async => put(FinanceData(
    accounts: data.accounts, entries: data.entries, snapshots: [...data.snapshots.where((r) => r.id != s.id), s], budgets: data.budgets));
  @override
  Future<void> deleteMoneyEntry(String id) async => put(FinanceData(accounts: data.accounts,
    entries: data.entries.where((e) => e.id != id).toList(), snapshots: data.snapshots, budgets: data.budgets));
  @override
  Future<void> deleteSnapshot(String id) async => put(FinanceData(accounts: data.accounts,
    entries: data.entries, snapshots: data.snapshots.where((s) => s.id != id).toList(), budgets: data.budgets));
  @override
  Future<void> saveBudget(MonthlyBudget b) async => put(FinanceData(accounts: data.accounts,
    entries: data.entries, snapshots: data.snapshots, budgets: [...data.budgets.where((r) => r.month != b.month), b]));
  @override
  Future<void> deleteBudget(String month) async => put(FinanceData(accounts: data.accounts,
    entries: data.entries, snapshots: data.snapshots, budgets: data.budgets.where((b) => b.month != month).toList()));
  @override
  Future<int> importAll(List<LifeRecord> records, FinanceData finance) => throw UnimplementedError();
}

void main() {
  sqfliteFfiInit();
  test('money parsing uses exact integer cents, rejects ambiguous input and bounds', () {
    expect(parseMoney('0.10'), 10);
    expect(parseMoney('0.20')! + parseMoney('0.10')!, 30);
    expect(parseMoney('-12.3', signed: true), -1230);
    expect(money(-1230), '-12.30');
    expect(parseMoney('9999999999.99'), maxMoneyMinor);
    for (final input in ['', '1e3', '1,000', '1.001', '-2', 'NaN', '10000000000', '.2', '1.']) {
      expect(parseMoney(input), isNull, reason: input);
    }
  });
  test('transfers conserve total and never count as income or expense; snapshots do not accumulate', () {
    final data = FinanceData(accounts: [account('A'), account('B', balance: 0)], entries: [
      entry('income', direction: MoneyDirection.income, amount: 50),
      entry('expense', amount: 20),
      entry('transfer', direction: MoneyDirection.transfer, to: 'B', amount: 300),
    ], snapshots: [snapshot('observed', balance: 50000)]);
    data.validate();
    expect(data.balance('A'), 9730);
    expect(data.balance('B'), 300);
    expect(data.balance('A') + data.balance('B'), 10030);
    expect(data.monthlyTotal('2020-01', MoneyDirection.income), 50);
    expect(data.monthlyTotal('2020-01', MoneyDirection.expense), 20);
    expect(data.balance('A', throughDate: '2020-01-01'), 10000);
    expect(data.balance('A', throughDate: '2019-12-31'), 0);
  });
  test('invalid references, self transfers, dates and duplicate observations are rejected', () {
    for (final bad in [entry('self', direction: MoneyDirection.transfer, to: 'A'),
      entry('missing', from: 'missing'), entry('zero', amount: 0),
      entry('negative', amount: -1), entry('early', date: '2019-12-31'),
      entry('bad-date', date: '2020-02-31'), entry('future', date: '2100-01-01'),
      entry('wrong-destination', to: 'B')]) {
      expect(() => FinanceData(accounts: [account('A'), account('B')], entries: [bad]).validate(), throwsFormatException);
    }
    expect(() => FinanceData(accounts: [account('A')], snapshots: [snapshot('one'), snapshot('two')]).validate(), throwsFormatException);
    expect(() => FinanceData(accounts: [account('A'), account('A')]).validate(), throwsFormatException);
  });
  test('schema v2 upgrades with old records, theme and task settings preserved', () async {
    final db = await database();
    final old = await databaseFactoryFfi.openDatabase(db.path, options: OpenDatabaseOptions(version: 2,
      onCreate: (sql, version) async {
        await sql.execute('CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, kind TEXT NOT NULL, local_date TEXT NOT NULL, occurred_at TEXT NOT NULL, timezone TEXT NOT NULL, title TEXT NOT NULL, note TEXT NOT NULL, privacy TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, details TEXT NOT NULL)');
        await sql.execute('CREATE TABLE settings (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)');
      }));
    final record = LifeRecord.create(id: 'old', kind: RecordKind.task, date: DateTime(2020),
      title: 'private task', note: 'keep', private: true, details: {'repeat': 'daily', 'reminder_minute': 540});
    await old.insert('records', record.toMap());
    await old.insert('settings', {'key': 'theme', 'value': 'dark'});
    await old.close();
    expect((await db.store.listRecords()).single.toMap(), record.toMap());
    expect(await db.store.readSetting('theme'), 'dark');
    await db.store.saveAccount(account('A'));
    await db.store.close();
    expect((await db.store.readFinance()).accounts.single.id, 'A');
    expect((await db.store.listRecords()).single.toMap(), record.toMap());
  });
  test('editing and deleting transfer update both sides, rollback on failure, persist across restart', () async {
    final db = await database();
    await db.store.saveAccount(account('A'));
    await db.store.saveAccount(account('B', balance: 0));
    await db.store.saveMoneyEntry(entry('transfer', direction: MoneyDirection.transfer, to: 'B', amount: 1000));
    expect((await db.store.readFinance()).balance('B'), 1000);
    final raw = await databaseFactoryFfi.openDatabase(db.path);
    await raw.execute("CREATE TRIGGER reject_update BEFORE UPDATE ON money_entries BEGIN SELECT RAISE(ABORT, 'synthetic'); END");
    await expectLater(db.store.saveMoneyEntry(entry('transfer', direction: MoneyDirection.transfer, to: 'B', amount: 2000)), throwsA(isA<DatabaseException>()));
    expect((await db.store.readFinance()).balance('A'), 9000);
    await raw.execute('DROP TRIGGER reject_update');
    await db.store.saveMoneyEntry(entry('transfer', direction: MoneyDirection.transfer, to: 'B', amount: 2000));
    await db.store.close();
    expect((await db.store.readFinance()).balance('A'), 8000);
    expect((await db.store.readFinance()).balance('B'), 2000);
    await db.store.deleteMoneyEntry('transfer');
    expect((await db.store.readFinance()).balance('A'), 10000);
    expect((await db.store.readFinance()).balance('B'), 0);
  });
  test('archived accounts retain history and reject new writes until restored', () async {
    final db = await database();
    await db.store.saveAccount(account('A'));
    await db.store.saveMoneyEntry(entry('saved'));
    await db.store.saveAccount(account('A', archived: true));
    await expectLater(db.store.saveMoneyEntry(entry('blocked')), throwsFormatException);
    await expectLater(db.store.saveSnapshot(snapshot('blocked')), throwsFormatException);
    expect((await db.store.readFinance()).entries.single.id, 'saved');
    await db.store.saveAccount(account('A'));
    await db.store.saveSnapshot(snapshot('allowed'));
    await expectLater(db.store.saveAccount(account('A', date: '2020-02-01')), throwsFormatException);
    expect((await db.store.readFinance()).account('A').openingDate, '2020-01-01');
  });
  test('backup v3 round trips finances, v1 remains readable, corrupt bundle writes nothing', () async {
    final db = await database();
    final record = LifeRecord.create(id: 'record', kind: RecordKind.diary, date: DateTime(2020),
      title: 'diary', note: '', private: false);
    final data = FinanceData(accounts: [account('A'), account('B')],
      entries: [entry('transfer', direction: MoneyDirection.transfer, to: 'B')], snapshots: [snapshot('snap')]);
    final text = RecordBackup.encode([record], finance: data);
    final decoded = RecordBackup.decodeBundle(text);
    expect(decoded.finance.toMap(), data.toMap());
    expect(RecordBackup.decodeBundle(RecordBackup.encode([record])).finance.count, 0);
    expect(() => RecordBackup.decode(text), throwsFormatException); // Legacy reader never silently drops money.
    expect(await db.store.importAll(decoded.records, decoded.finance), 5);
    expect(await db.store.importAll(decoded.records, decoded.finance), 0);
    final broken = jsonDecode(text) as Map;
    ((broken['finance'] as Map)['entries'] as List).first['amount_minor'] = 1.2;
    expect(() => RecordBackup.decodeBundle(jsonEncode(broken)), throwsFormatException);
    final conflict = FinanceData(accounts: [account('A')], snapshots: [snapshot('other-id')]);
    final fresh = LifeRecord.create(id: 'new-record', kind: RecordKind.diary, date: DateTime(2020), title: 'new', note: '', private: false);
    await expectLater(db.store.importAll([fresh], conflict), throwsFormatException);
    expect((await db.store.listRecords()).length, 1);
    expect((await db.store.readFinance()).snapshots.single.id, 'snap');
  });
  test('cross-domain backup import rolls back records and accounts on SQL failure', () async {
    final db = await database();
    await db.store.readFinance();
    final sql = await databaseFactoryFfi.openDatabase(db.path);
    await sql.execute("CREATE TRIGGER reject_snapshot BEFORE INSERT ON balance_snapshots BEGIN SELECT RAISE(ABORT, 'synthetic'); END");
    final record = LifeRecord.create(id: 'record', kind: RecordKind.diary, date: DateTime(2020), title: 'test', note: '', private: false);
    await expectLater(db.store.importAll([record], FinanceData(accounts: [account('A')], snapshots: [snapshot('snap')])), throwsA(isA<DatabaseException>()));
    expect(await db.store.listRecords(), isEmpty);
    expect((await db.store.readFinance()).count, 0);
  });

  testWidgets('account creation and expense editor reject precision mistakes before saving', (tester) async {
    final store = MemoryFinanceStore();
    Future<void> show(FinanceEdit mode) async {
      final data = await store.readFinance();
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body:
        TextButton(onPressed: () => showFinanceEditor(context, store: store, data: data, mode: mode), child: const Text('open'))))));
      await tester.tap(find.text('open')); await tester.pumpAndSettle();
    }
    await show(FinanceEdit.account);
    await tester.enterText(find.byKey(const ValueKey('account-name')), '工资卡');
    await tester.enterText(find.byKey(const ValueKey('finance-amount')), '100.10');
    await tester.tap(find.text('保存账本'));
    await tester.pumpAndSettle();
    expect((await store.readFinance()).accounts.single.openingMinor, 10010);
    await tester.pumpWidget(const SizedBox.shrink());
    await show(FinanceEdit.entry);
    await tester.enterText(find.byKey(const ValueKey('finance-amount')), '0.001');
    await tester.tap(find.text('保存账本')); await tester.pumpAndSettle();
    expect(find.textContaining('最多两位小数'), findsOneWidget);
    expect((await store.readFinance()).entries, isEmpty);
    await tester.enterText(find.byKey(const ValueKey('finance-amount')), '0.10');
    await tester.tap(find.text('保存账本'));
    await tester.pumpAndSettle();
    final data = (await store.readFinance());
    expect(data.balance(data.accounts.single.id), 10000);
  });

  testWidgets('finance stays off home, opens independently and supports narrow dark layout', (tester) async {
    final store = MemoryFinanceStore();
    await store.saveAccount(account('机密账户', balance: 123456789));
    await store.writeSetting('theme', 'dark');
    tester.view.physicalSize = const Size(360, 800); tester.view.devicePixelRatio = 1;
    addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); });
    await tester.pumpWidget(LifeManagerApp(store: store, reminders: TestReminders()));
    await tester.pumpAndSettle();
    expect(find.textContaining('1234567.89'), findsNothing);
    expect(find.textContaining('机密账户'), findsNothing);
    await tester.tap(find.text('我的')); await tester.pumpAndSettle();
    await tester.tap(find.text('财务管理'));
    await tester.pumpAndSettle();
    expect(find.byType(FinancePage), findsOneWidget);
    expect(find.textContaining('1234567.89'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.tap(find.widgetWithText(ChoiceChip, '收支流水')); await tester.pumpAndSettle();
    expect(find.text('本月没有匹配的流水。'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '余额快照')); await tester.pumpAndSettle();
    expect(find.text('还没有匹配的余额快照。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed finance save keeps input and retry succeeds; discard requires confirmation', (tester) async {
    final store = MemoryFinanceStore()..fail = true;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body:
      TextButton(onPressed: () => showFinanceEditor(context, store: store, data: store.data,
        mode: FinanceEdit.account), child: const Text('open'))))));
    await tester.tap(find.text('open')); await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('account-name')), '保留输入');
    await tester.enterText(find.byKey(const ValueKey('finance-amount')), '12.34');
    await tester.tap(find.text('保存账本')); await tester.pumpAndSettle();
    expect(store.data.accounts, isEmpty);
    expect(find.text('保存失败，输入已保留，请重试。'), findsWidgets);
    expect(tester.widget<TextFormField>(find.byKey(const ValueKey('finance-amount'))).controller!.text, '12.34');
    await tester.tap(find.byTooltip('关闭账本编辑')); await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await tester.tap(find.text('继续编辑')); await tester.pumpAndSettle();
    store.fail = false;
    await tester.tap(find.text('保存账本')); await tester.pumpAndSettle();
    expect(store.data.accounts.single.openingMinor, 1234);
    expect(find.text('open'), findsOneWidget);
  });


  testWidgets('transfer selection, deletion confirmation and snapshot editing work end to end', (tester) async {
    final store = MemoryFinanceStore();
    await store.saveAccount(account('A'));
    await store.saveAccount(account('B'));
    await tester.pumpWidget(MaterialApp(home: FinancePage(store: store)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '收支流水')); await tester.pumpAndSettle();
    await tester.tap(find.text('新增流水')); await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '转账')); await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('finance-destination'))); await tester.pumpAndSettle();
    await tester.tap(find.text('B').last); await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('finance-amount')));
    await tester.enterText(find.byKey(const ValueKey('finance-amount')), '50.00');
    await tester.tap(find.text('保存账本')); await tester.pumpAndSettle();
    expect(store.data.entries.single.direction, MoneyDirection.transfer);
    expect(store.data.balance('A'), 5000); expect(store.data.balance('B'), 15000);
    await tester.scrollUntilVisible(find.text('删除流水'), 150,
      scrollable: find.descendant(of: find.byType(FinancePage), matching: find.byType(Scrollable)).first); await tester.pumpAndSettle();
    await tester.tap(find.text('删除流水')); await tester.pumpAndSettle();
    await tester.tap(find.text('取消')); await tester.pumpAndSettle();
    expect(store.data.entries, hasLength(1));
    await tester.tap(find.text('删除流水')); await tester.pumpAndSettle();
    await tester.tap(find.text('确认删除')); await tester.pumpAndSettle();
    expect(store.data.entries, isEmpty); expect(store.data.balance('A'), 10000);
    await tester.scrollUntilVisible(find.widgetWithText(ChoiceChip, '余额快照'), -150,
      scrollable: find.descendant(of: find.byType(FinancePage), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '余额快照')); await tester.pumpAndSettle();
    await tester.tap(find.text('新增余额快照')); await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('finance-amount')), '72.99');
    await tester.tap(find.text('保存账本')); await tester.pumpAndSettle();
    expect(store.data.snapshots.single.balanceMinor, 7299);
    expect(store.data.balance('A'), 10000);
    await tester.scrollUntilVisible(find.text('编辑快照'), 150,
      scrollable: find.descendant(of: find.byType(FinancePage), matching: find.byType(Scrollable)).first); await tester.pumpAndSettle();
    await tester.tap(find.text('编辑快照')); await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('finance-amount')), '80.01');
    await tester.tap(find.text('保存账本')); await tester.pumpAndSettle();
    expect(store.data.snapshots.single.balanceMinor, 8001);
    expect(store.data.balance('A'), 10000);
  });

  testWidgets('authenticated export includes finance and ordinary records in one v3 backup', (tester) async {
    final store = MemoryFinanceStore();
    await store.saveAccount(account('A'));
    await store.saveMoneyEntry(entry('expense'));
    final files = FakeFiles();
    await tester.pumpWidget(MaterialApp(home: BackupPage(store: store,
      auth: FakeDeviceAuth()..allowed = true, files: files, onImported: () async {})));
    await tester.tap(find.text('导出备份'));
    await tester.pump(); await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('财务账本，文件未加密'), findsOneWidget);
    await tester.tap(find.text('继续')); await tester.pumpAndSettle();
    final bundle = RecordBackup.decodeBundle(files.saved!);
    expect(bundle.finance.entries.single.amountMinor, 100);
    expect(bundle.finance.accounts.single.id, 'A');
    expect(find.text('备份文件已保存。'), findsOneWidget);
  });

}
