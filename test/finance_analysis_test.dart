import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/record_backup.dart';
import 'package:life_manager/domain/finance.dart';
import 'package:life_manager/domain/finance_analysis.dart';
import 'package:life_manager/domain/life_record.dart';
import 'package:life_manager/features/finance/budget_editor.dart';
import 'package:life_manager/features/finance/finance_page.dart';
import 'package:life_manager/features/finance/finance_analysis_view.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'finance_test.dart' show account, entry, snapshot, database, MemoryFinanceStore;

void main() {
  sqfliteFfiInit();
  test('analysis keeps archived history and excludes transfers, opening amounts and snapshots', () {
    final data = FinanceData(accounts: [account('A', balance: 999999), account('B', archived: true)], entries: [
      entry('one', amount: 10, date: '2020-02-29'),
      entry('two', from: 'B', amount: 20, date: '2020-02-28'),
      entry('pay', direction: MoneyDirection.income, amount: 100, date: '2020-02-01'),
      entry('move', direction: MoneyDirection.transfer, to: 'B', amount: 600, date: '2020-02-02'),
      entry('prior', amount: 5, date: '2020-01-31'),
    ], snapshots: [snapshot('observed', balance: 800000)],
      budgets: [const MonthlyBudget(month: '2020-02', amountMinor: 50)]);
    data.validate();
    final analysis = FinanceAnalysis(data);
    final feb = analysis.summary('2020-02');
    expect([feb.income, feb.expense, feb.net, feb.count], [100, 30, 70, 3]);
    expect(analysis.expenses('2020-02').single.amountMinor, 30);
    expect(analysis.expenses('2020-02').single.count, 2);
    expect(analysis.summary('2020-01').expense, 5);
    expect(analysis.summary('2020-03').count, 0);
  });

  test('trend fills missing months, crosses years and stops at supported lower bound', () {
    final analysis = FinanceAnalysis(FinanceData(entries: [entry('last', date: '2020-12-31')]));
    final rows = analysis.trend(DateTime(2021, 2));
    expect(rows.map((r) => r.month), ['2020-09', '2020-10', '2020-11', '2020-12', '2021-01', '2021-02']);
    expect(rows.map((r) => r.expense), [0, 0, 0, 100, 0, 0]);
    expect(analysis.trend(DateTime(1900)).map((r) => r.month), ['1900-01']);
  });

  test('category totals sort by spending and recalculate after an edit or deletion', () {
    final food = entry('food', amount: 11);
    final travel = MoneyEntry(id: 'travel', direction: MoneyDirection.expense, accountId: 'A',
      localDate: '2020-01-02', amountMinor: 99, category: '交通', note: '',
      createdAt: '2020-01-02T00:00:00Z', updatedAt: '2020-01-02T00:00:00Z');
    final before = FinanceAnalysis(FinanceData(entries: [food, travel]));
    expect(before.expenses('2020-01').map((c) => c.category), ['交通', '餐饮']);
    final after = FinanceAnalysis(FinanceData(entries: [entry('food', amount: 7)]));
    expect(after.summary('2020-01').expense, 7);
    expect(after.expenses('2020-01').map((c) => c.category), ['餐饮']);
  });

  test('budget rejects malformed months, nonpositive amounts, overflow and duplicate months', () {
    for (final month in ['2020-00', '2020-13', '2020-1', '1899-12', '2101-01', '2020-01-01']) {
      expect(() => MonthlyBudget(month: month, amountMinor: 1).validate(), throwsFormatException);
    }
    for (final amount in [0, -1, maxMoneyMinor + 1]) {
      expect(() => MonthlyBudget(month: '2020-01', amountMinor: amount).validate(), throwsFormatException);
    }
    const b = MonthlyBudget(month: '2020-01', amountMinor: 1);
    expect(() => const FinanceData(budgets: [b, b]).validate(), throwsFormatException);
    const MonthlyBudget(month: '2100-12', amountMinor: maxMoneyMinor).validate();
  });

  test('schema v3 upgrades without changing records, finances, reminders or theme; budget persists', () async {
    final db = await database();
    final old = await databaseFactoryFfi.openDatabase(db.path, options: OpenDatabaseOptions(version: 3,
      onCreate: (sql, _) async {
        await sql.execute('CREATE TABLE records (id TEXT PRIMARY KEY NOT NULL, kind TEXT NOT NULL, local_date TEXT NOT NULL, occurred_at TEXT NOT NULL, timezone TEXT NOT NULL, title TEXT NOT NULL, note TEXT NOT NULL, privacy TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, details TEXT NOT NULL)');
        await sql.execute('CREATE TABLE settings (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)');
        await sql.execute('CREATE TABLE accounts (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, currency TEXT NOT NULL, opening_date TEXT NOT NULL, opening_minor INTEGER NOT NULL, archived INTEGER NOT NULL)');
        await sql.execute('CREATE TABLE money_entries (id TEXT PRIMARY KEY NOT NULL, direction TEXT NOT NULL, account_id TEXT NOT NULL REFERENCES accounts(id), destination_id TEXT REFERENCES accounts(id), local_date TEXT NOT NULL, amount_minor INTEGER NOT NULL, category TEXT NOT NULL, note TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)');
        await sql.execute('CREATE TABLE balance_snapshots (id TEXT PRIMARY KEY NOT NULL, account_id TEXT NOT NULL REFERENCES accounts(id), local_date TEXT NOT NULL, balance_minor INTEGER NOT NULL, note TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, UNIQUE(account_id, local_date))');
      }));
    final record = LifeRecord.create(id: 'old', kind: RecordKind.task, date: DateTime(2020), title: 'old', note: 'private',
      private: true, details: {'reminder_minute': 540, 'repeat': 'weekly'});
    await old.insert('records', record.toMap());
    await old.insert('settings', {'key': 'theme', 'value': 'dark'});
    await old.insert('accounts', account('A').toMap());
    await old.insert('money_entries', entry('old-entry').toMap());
    await old.insert('balance_snapshots', snapshot('old-snapshot').toMap());
    await old.close();
    final finance = await db.store.readFinance();
    expect(finance.budgets, isEmpty);
    expect(finance.accounts.single.toMap(), account('A').toMap());
    expect(finance.entries.single.toMap(), entry('old-entry').toMap());
    expect(finance.snapshots.single.toMap(), snapshot('old-snapshot').toMap());
    expect((await db.store.listRecords()).single.toMap(), record.toMap());
    expect(await db.store.readSetting('theme'), 'dark');
    await db.store.saveBudget(const MonthlyBudget(month: '2020-01', amountMinor: 100));
    await db.store.saveBudget(const MonthlyBudget(month: '2020-02', amountMinor: 200));
    await db.store.saveBudget(const MonthlyBudget(month: '2020-01', amountMinor: 150));
    await db.store.close();
    expect((await db.store.readFinance()).budget('2020-01')!.amountMinor, 150);
    await db.store.deleteBudget('2020-01');
    final after = await db.store.readFinance();
    expect(after.budget('2020-01'), isNull);
    expect(after.budget('2020-02')!.amountMinor, 200);
    expect(after.balance('A'), 9900);
    expect(after.snapshots.single.id, 'old-snapshot');
    expect((await db.store.listRecords()).single.toMap(), record.toMap());
  });

  test('backup v3 preserves budgets, reads genuine v2 and v1, rejects broken or downgraded budgets', () {
    const data = FinanceData(budgets: [MonthlyBudget(month: '2020-01', amountMinor: 12345)]);
    final text = RecordBackup.encode([], finance: data);
    expect(jsonDecode(text)['version'], 3);
    expect(RecordBackup.decodeBundle(text).finance.budgets.single.amountMinor, 12345);
    final oldV2 = {'format': 'life_manager_backup', 'version': 2, 'records': [],
      'finance': {'accounts': [account('A').toMap()], 'entries': [entry('one').toMap()], 'snapshots': []}};
    expect(RecordBackup.decodeBundle(jsonEncode(oldV2)).finance.entries.single.id, 'one');
    expect(RecordBackup.decodeBundle(jsonEncode(oldV2)).finance.budgets, isEmpty);
    expect(RecordBackup.decodeBundle(RecordBackup.encode([])).finance.count, 0);
    for (final bad in [null, {}, [{'month': '2020-01', 'amount_minor': 1.1}],
      [{'month': '2020-13', 'amount_minor': 100}]]) {
      final broken = jsonDecode(text) as Map;
      broken['finance']['budgets'] = bad;
      expect(() => RecordBackup.decodeBundle(jsonEncode(broken)), throwsFormatException);
    }
    final downgraded = jsonDecode(text) as Map;
    downgraded['version'] = 2;
    expect(() => RecordBackup.decodeBundle(jsonEncode(downgraded)), throwsFormatException);
  });

  test('budget import keeps existing months and SQL failure rolls back all imported domains', () async {
    final db = await database();
    await db.store.saveBudget(const MonthlyBudget(month: '2020-01', amountMinor: 100));
    final added = await db.store.importAll([], const FinanceData(budgets: [
      MonthlyBudget(month: '2020-01', amountMinor: 200), MonthlyBudget(month: '2020-02', amountMinor: 300)]));
    expect(added, 1);
    expect((await db.store.readFinance()).budget('2020-01')!.amountMinor, 100);
    final sql = await databaseFactoryFfi.openDatabase(db.path);
    await sql.execute("CREATE TRIGGER reject_budget BEFORE INSERT ON monthly_budgets BEGIN SELECT RAISE(ABORT, 'synthetic'); END");
    final record = LifeRecord.create(id: 'new', kind: RecordKind.diary, date: DateTime(2020), title: 'new', note: '', private: false);
    await expectLater(db.store.importAll([record], FinanceData(accounts: [account('A')], entries: [entry('one')],
      snapshots: [snapshot('one')], budgets: [const MonthlyBudget(month: '2020-03', amountMinor: 500)])), throwsA(isA<DatabaseException>()));
    final data = await db.store.readFinance();
    expect(await db.store.listRecords(), isEmpty);
    expect(data.accounts, isEmpty); expect(data.entries, isEmpty); expect(data.snapshots, isEmpty);
    expect(data.budgets.length, 2); expect(data.budget('2020-03'), isNull);
    await expectLater(db.store.saveBudget(const MonthlyBudget(month: '2020-01', amountMinor: 999)), throwsA(isA<DatabaseException>()));
    expect((await db.store.readFinance()).budget('2020-01')!.amountMinor, 100);
  });

  testWidgets('budget editor validates cents, preserves failed input and confirms unsaved exit', (tester) async {
    final store = MemoryFinanceStore()..fail = true;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(body: TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BudgetEditor(store: store, month: '2020-01'))),
      child: const Text('open'))))));
    await tester.tap(find.text('open')); await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('budget-amount')), '0.001');
    await tester.tap(find.text('保存预算')); await tester.pumpAndSettle();
    expect(find.textContaining('请输入大于零'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('budget-amount')), '12.34');
    await tester.tap(find.text('保存预算')); await tester.pumpAndSettle();
    expect(find.textContaining('输入已保留'), findsOneWidget);
    expect(tester.widget<TextFormField>(find.byKey(const ValueKey('budget-amount'))).controller!.text, '12.34');
    await tester.tap(find.byTooltip('关闭预算编辑')); await tester.pumpAndSettle();
    expect(find.text('放弃未保存的预算？'), findsOneWidget);
    await tester.tap(find.text('继续编辑')); await tester.pumpAndSettle();
    store.fail = false;
    await tester.tap(find.text('保存预算')); await tester.pumpAndSettle();
    expect(store.data.budget('2020-01')!.amountMinor, 1234);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('analysis sets budget, reports overspend, preserves flows on removal and selects trend month', (tester) async {
    final now = DateTime.now(), store = MemoryFinanceStore();
    final month = financeMonth(now), day = '${financeMonth(now)}-01';
    store.data = FinanceData(accounts: [account('A')], entries: [entry('cost', amount: 20000, date: day)]);
    await tester.pumpWidget(MaterialApp(home: FinancePage(store: store)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '分析与预算')); await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('设置本月预算')); await tester.pumpAndSettle();
    await tester.tap(find.text('设置本月预算')); await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('budget-amount')), '100');
    await tester.tap(find.text('保存预算')); await tester.pumpAndSettle();
    expect(store.data.budget(month)!.amountMinor, 10000);
    expect(find.text('已超支 ¥ 100.00'), findsOneWidget);
    await tester.ensureVisible(find.text('移除本月预算')); await tester.pumpAndSettle();
    await tester.tap(find.text('移除本月预算')); await tester.pumpAndSettle();
    await tester.tap(find.text('取消')); await tester.pumpAndSettle();
    expect(store.data.budgets.length, 1);
    store.fail = true;
    await tester.tap(find.text('移除本月预算')); await tester.pumpAndSettle();
    await tester.tap(find.text('确认移除')); await tester.pumpAndSettle();
    expect(store.data.budgets.length, 1);
    expect(find.text('预算移除失败，请重试。'), findsOneWidget);
    store.fail = false;
    await tester.tap(find.text('移除本月预算')); await tester.pumpAndSettle();
    await tester.tap(find.text('确认移除')); await tester.pumpAndSettle();
    expect(store.data.budgets, isEmpty); expect(store.data.entries.single.id, 'cost');
    final prior = financeMonth(DateTime(now.year, now.month - 1));
    await tester.ensureVisible(find.byKey(ValueKey('trend-$prior'))); await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('trend-$prior'))); await tester.pumpAndSettle();
    expect(find.text(prior), findsOneWidget);
    expect(find.text('这个月尚无收支流水；零值不代表没有实际消费。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large money and text fit narrow dark analysis; empty budget and exact limit remain finite', (tester) async {
    tester.view.physicalSize = const Size(360, 800); tester.view.devicePixelRatio = 1;
    addTearDown(() { tester.view.resetPhysicalSize(); tester.view.resetDevicePixelRatio(); });
    final data = FinanceData(entries: [entry('large', amount: maxMoneyMinor)],
      budgets: [const MonthlyBudget(month: '2020-01', amountMinor: maxMoneyMinor)]);
    await tester.pumpWidget(MaterialApp(theme: ThemeData.dark(), builder: (context, child) =>
      MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
      home: Scaffold(body: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(20),
        child: FinanceAnalysisView(data: data, month: DateTime(2020),
          onEditBudget: () {}, onRemoveBudget: () {}, onSelectMonth: (_) {}))))));
    await tester.pumpAndSettle();
    expect(find.text('预算刚好用完'), findsOneWidget);
    expect(tester.takeException(), isNull);
    for (final bar in tester.widgetList<LinearProgressIndicator>(find.byType(LinearProgressIndicator))) {
      expect(bar.value!.isFinite, isTrue);
      expect(bar.value, inInclusiveRange(0.0, 1.0));
    }
  });
}
