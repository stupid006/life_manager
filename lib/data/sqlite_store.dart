import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../domain/life_record.dart';
import 'record_store.dart';
import 'finance_store.dart';
import '../domain/finance.dart';

class SqliteStore implements RecordStore, FinanceStore {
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
      version: 4,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute("ALTER TABLE records ADD COLUMN details TEXT NOT NULL DEFAULT '{}'");
        }
        if (oldVersion < 3) await _createFinance(db);
        if (oldVersion < 4) await _createBudgets(db);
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
        await _createFinance(db);
        await _createBudgets(db);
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

  static Future<void> _createFinance(DatabaseExecutor db) async {
    await db.execute("CREATE TABLE accounts (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, currency TEXT NOT NULL CHECK(currency = 'CNY'), opening_date TEXT NOT NULL, opening_minor INTEGER NOT NULL, archived INTEGER NOT NULL CHECK(archived IN (0,1)))");
    await db.execute("CREATE TABLE money_entries (id TEXT PRIMARY KEY NOT NULL, direction TEXT NOT NULL CHECK(direction IN ('income','expense','transfer')), account_id TEXT NOT NULL REFERENCES accounts(id), destination_id TEXT REFERENCES accounts(id), local_date TEXT NOT NULL, amount_minor INTEGER NOT NULL CHECK(amount_minor > 0), category TEXT NOT NULL, note TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, CHECK((direction = 'transfer' AND destination_id IS NOT NULL AND account_id != destination_id) OR (direction != 'transfer' AND destination_id IS NULL)))");
    await db.execute('CREATE INDEX money_date_idx ON money_entries(local_date, account_id)');
    await db.execute('CREATE TABLE balance_snapshots (id TEXT PRIMARY KEY NOT NULL, account_id TEXT NOT NULL REFERENCES accounts(id), local_date TEXT NOT NULL, balance_minor INTEGER NOT NULL, note TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL, UNIQUE(account_id, local_date))');
  }

  static Future<void> _createBudgets(DatabaseExecutor db) => db.execute(
    'CREATE TABLE monthly_budgets (month TEXT PRIMARY KEY NOT NULL, amount_minor INTEGER NOT NULL CHECK(amount_minor > 0 AND amount_minor <= 999999999999))');

  Future<FinanceData> _readFinance(DatabaseExecutor db) async => FinanceData(
    accounts: (await db.query('accounts', orderBy: 'archived, name')).map(MoneyAccount.fromMap).toList(),
    entries: (await db.query('money_entries', orderBy: 'local_date DESC, created_at DESC')).map(MoneyEntry.fromMap).toList(),
    snapshots: (await db.query('balance_snapshots', orderBy: 'local_date DESC')).map(BalanceSnapshot.fromMap).toList(),
    budgets: (await db.query('monthly_budgets', orderBy: 'month DESC')).map(MonthlyBudget.fromMap).toList());

  @override
  Future<FinanceData> readFinance() async => _readFinance(await _db);

  Future<void> _upsert(DatabaseExecutor db, String table, Map<String, Object?> row) async {
    final existing = await db.query(table, columns: ['id'], where: 'id = ?', whereArgs: [row['id']]);
    if (existing.isEmpty) { await db.insert(table, row); }
    else { await db.update(table, row, where: 'id = ?', whereArgs: [row['id']]); }
  }

  @override
  Future<void> saveAccount(MoneyAccount account) async {
    final db = await _db;
    await db.transaction((txn) async {
      final current = await _readFinance(txn);
      FinanceData(accounts: [...current.accounts.where((a) => a.id != account.id), account],
        entries: current.entries, snapshots: current.snapshots, budgets: current.budgets).validate();
      await _upsert(txn, 'accounts', account.toMap());
    });
  }

  @override
  Future<void> saveMoneyEntry(MoneyEntry entry) async {
    final db = await _db;
    await db.transaction((txn) async {
      final current = await _readFinance(txn);
      final updated = FinanceData(accounts: current.accounts,
        entries: [...current.entries.where((e) => e.id != entry.id), entry], snapshots: current.snapshots, budgets: current.budgets);
      updated.validate();
      if (updated.account(entry.accountId).archived ||
          (entry.destinationId != null && updated.account(entry.destinationId!).archived)) {
        throw const FormatException('请先恢复已归档账户，再编辑流水');
      }
      await _upsert(txn, 'money_entries', entry.toMap());
    });
  }

  @override
  Future<void> saveSnapshot(BalanceSnapshot snapshot) async {
    final db = await _db;
    await db.transaction((txn) async {
      final current = await _readFinance(txn);
      final updated = FinanceData(accounts: current.accounts, entries: current.entries,
        snapshots: [...current.snapshots.where((s) => s.id != snapshot.id), snapshot], budgets: current.budgets);
      updated.validate();
      if (updated.account(snapshot.accountId).archived) throw const FormatException('请先恢复已归档账户');
      await _upsert(txn, 'balance_snapshots', snapshot.toMap());
    });
  }

  Future<void> _deleteFinance(String table, String id) async {
    final count = await (await _db).delete(table, where: 'id = ?', whereArgs: [id]);
    if (count != 1) throw StateError('Entry not found');
  }
  @override
  Future<void> deleteMoneyEntry(String id) => _deleteFinance('money_entries', id);
  @override
  Future<void> deleteSnapshot(String id) => _deleteFinance('balance_snapshots', id);

  @override
  Future<void> saveBudget(MonthlyBudget budget) async {
    budget.validate();
    final db = await _db;
    await db.transaction((txn) async {
      final current = await _readFinance(txn);
      FinanceData(accounts: current.accounts, entries: current.entries, snapshots: current.snapshots,
        budgets: [...current.budgets.where((b) => b.month != budget.month), budget]).validate();
      await txn.insert('monthly_budgets', budget.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  @override
  Future<void> deleteBudget(String month) async {
    final count = await (await _db).delete('monthly_budgets', where: 'month = ?', whereArgs: [month]);
    if (count != 1) throw StateError('Budget not found');
  }

  @override
  Future<int> importAll(List<LifeRecord> records, FinanceData finance) async {
    finance.validate();
    final db = await _db;
    return db.transaction((txn) async {
      final current = await _readFinance(txn);
      final accountIds = current.accounts.map((a) => a.id).toSet();
      final entryIds = current.entries.map((e) => e.id).toSet();
      final snapshotIds = current.snapshots.map((s) => s.id).toSet();
      final budgetMonths = current.budgets.map((b) => b.month).toSet();
      final accounts = finance.accounts.where((a) => !accountIds.contains(a.id)).toList();
      final entries = finance.entries.where((e) => !entryIds.contains(e.id)).toList();
      final snapshots = finance.snapshots.where((s) => !snapshotIds.contains(s.id)).toList();
      final budgets = finance.budgets.where((b) => !budgetMonths.contains(b.month)).toList();
      FinanceData(accounts: [...current.accounts, ...accounts], entries: [...current.entries, ...entries],
        snapshots: [...current.snapshots, ...snapshots], budgets: [...current.budgets, ...budgets]).validate();
      var added = 0;
      for (final record in records) {
        if ((await txn.query('records', columns: ['id'], where: 'id = ?', whereArgs: [record.id])).isNotEmpty) continue;
        await txn.insert('records', record.toMap()); added++;
      }
      for (final a in accounts) { await txn.insert('accounts', a.toMap()); added++; }
      for (final e in entries) { await txn.insert('money_entries', e.toMap()); added++; }
      for (final s in snapshots) { await txn.insert('balance_snapshots', s.toMap()); added++; }
      for (final b in budgets) { await txn.insert('monthly_budgets', b.toMap()); added++; }
      return added;
    });
  }

}
