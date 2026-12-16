import '../core/date_utils.dart';

const maxMoneyMinor = 999999999999;

int? parseMoney(String input, {bool signed = false}) {
  final text = input.trim();
  if (!RegExp(signed ? r'^-?\d{1,10}(\.\d{1,2})?$' : r'^\d{1,10}(\.\d{1,2})?$').hasMatch(text)) return null;
  final negative = text.startsWith('-');
  final parts = (negative ? text.substring(1) : text).split('.');
  final minor = int.parse(parts[0]) * 100 + (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
  return minor > maxMoneyMinor ? null : negative ? -minor : minor;
}

String money(int minor) => '${minor < 0 ? '-' : ''}${minor.abs() ~/ 100}.${(minor.abs() % 100).toString().padLeft(2, '0')}';

enum MoneyDirection {
  expense('支出'), income('收入'), transfer('转账');
  const MoneyDirection(this.label);
  final String label;
  List<String> get categories => switch (this) {
    MoneyDirection.expense => ['餐饮', '交通', '住房', '购物', '健康', '娱乐', '其他'],
    MoneyDirection.income => ['工资', '奖金', '其他'],
    MoneyDirection.transfer => ['转账'],
  };
}

class MoneyAccount {
  const MoneyAccount({required this.id, required this.name, required this.openingDate,
    required this.openingMinor, this.currency = 'CNY', this.archived = false});
  final String id, name, openingDate, currency;
  final int openingMinor;
  final bool archived;
  Map<String, Object?> toMap() => {'id': id, 'name': name, 'currency': currency,
    'opening_date': openingDate, 'opening_minor': openingMinor, 'archived': archived ? 1 : 0};
  factory MoneyAccount.fromMap(Map<String, Object?> m) {
    if (m['archived'] is! int || (m['archived'] != 0 && m['archived'] != 1)) throw const FormatException('账户归档标记无效');
    return MoneyAccount(id: m['id'] as String, name: m['name'] as String,
      currency: m['currency'] as String, openingDate: m['opening_date'] as String,
      openingMinor: m['opening_minor'] as int, archived: m['archived'] == 1);
  }
}

class MoneyEntry {
  const MoneyEntry({required this.id, required this.direction, required this.accountId,
    required this.localDate, required this.amountMinor, required this.category,
    required this.note, required this.createdAt, required this.updatedAt, this.destinationId});
  final String id, accountId, localDate, category, note, createdAt, updatedAt;
  final String? destinationId;
  final MoneyDirection direction;
  final int amountMinor;
  Map<String, Object?> toMap() => {'id': id, 'direction': direction.name,
    'account_id': accountId, 'destination_id': destinationId, 'local_date': localDate,
    'amount_minor': amountMinor, 'category': category, 'note': note,
    'created_at': createdAt, 'updated_at': updatedAt};
  factory MoneyEntry.fromMap(Map<String, Object?> m) => MoneyEntry(id: m['id'] as String,
    direction: MoneyDirection.values.byName(m['direction'] as String), accountId: m['account_id'] as String,
    destinationId: m['destination_id'] as String?, localDate: m['local_date'] as String,
    amountMinor: m['amount_minor'] as int, category: m['category'] as String,
    note: m['note'] as String, createdAt: m['created_at'] as String, updatedAt: m['updated_at'] as String);
}

class BalanceSnapshot {
  const BalanceSnapshot({required this.id, required this.accountId, required this.localDate,
    required this.balanceMinor, required this.note, required this.createdAt, required this.updatedAt});
  final String id, accountId, localDate, note, createdAt, updatedAt;
  final int balanceMinor;
  Map<String, Object?> toMap() => {'id': id, 'account_id': accountId, 'local_date': localDate,
    'balance_minor': balanceMinor, 'note': note, 'created_at': createdAt, 'updated_at': updatedAt};
  factory BalanceSnapshot.fromMap(Map<String, Object?> m) => BalanceSnapshot(id: m['id'] as String,
    accountId: m['account_id'] as String, localDate: m['local_date'] as String,
    balanceMinor: m['balance_minor'] as int, note: m['note'] as String,
    createdAt: m['created_at'] as String, updatedAt: m['updated_at'] as String);
}

class MonthlyBudget {
  const MonthlyBudget({required this.month, required this.amountMinor});
  final String month;
  final int amountMinor;
  Map<String, Object?> toMap() => {'month': month, 'amount_minor': amountMinor};
  factory MonthlyBudget.fromMap(Map<String, Object?> m) => MonthlyBudget(
    month: m['month'] as String, amountMinor: m['amount_minor'] as int);
  void validate() {
    if (!RegExp(r'^(19\d{2}|20\d{2}|2100)-(0[1-9]|1[0-2])$').hasMatch(month) ||
        amountMinor <= 0 || amountMinor > maxMoneyMinor) {
      throw const FormatException('预算月份或金额无效，金额须大于零且不超出范围');
    }
  }
}

class FinanceData {
  const FinanceData({this.accounts = const [], this.entries = const [], this.snapshots = const [], this.budgets = const []});
  final List<MoneyAccount> accounts;
  final List<MoneyEntry> entries;
  final List<BalanceSnapshot> snapshots;
  final List<MonthlyBudget> budgets;
  int get count => accounts.length + entries.length + snapshots.length + budgets.length;
  MonthlyBudget? budget(String month) => budgets.where((b) => b.month == month).firstOrNull;
  MoneyAccount account(String id) => accounts.firstWhere((a) => a.id == id);
  Map<String, Object?> toMap() => {'accounts': accounts.map((a) => a.toMap()).toList(),
    'entries': entries.map((e) => e.toMap()).toList(), 'snapshots': snapshots.map((s) => s.toMap()).toList(),
    'budgets': budgets.map((b) => b.toMap()).toList()};
  factory FinanceData.fromMap(Map<String, Object?> m) {
    final data = FinanceData(
      accounts: (m['accounts'] as List).map((x) => MoneyAccount.fromMap(Map<String, Object?>.from(x as Map))).toList(),
      entries: (m['entries'] as List).map((x) => MoneyEntry.fromMap(Map<String, Object?>.from(x as Map))).toList(),
      snapshots: (m['snapshots'] as List).map((x) => BalanceSnapshot.fromMap(Map<String, Object?>.from(x as Map))).toList(),
      budgets: ((m['budgets'] ?? const []) as List).map((x) => MonthlyBudget.fromMap(Map<String, Object?>.from(x as Map))).toList());
    data.validate();
    return data;
  }

  int balance(String accountId, {String? throughDate}) {
    final a = account(accountId);
    if (throughDate != null && throughDate.compareTo(a.openingDate) < 0) return 0;
    var result = a.openingMinor;
    for (final e in entries) {
      if (throughDate != null && e.localDate.compareTo(throughDate) > 0) continue;
      if (e.accountId == accountId) result += e.direction == MoneyDirection.income ? e.amountMinor : -e.amountMinor;
      if (e.destinationId == accountId) result += e.amountMinor;
    }
    return result;
  }

  int monthlyTotal(String month, MoneyDirection direction) => entries.where((e) =>
    e.direction == direction && e.localDate.startsWith(month)).fold(0, (sum, e) => sum + e.amountMinor);

  BalanceSnapshot? latestSnapshot(String id) {
    final rows = snapshots.where((s) => s.accountId == id).toList()
      ..sort((a, b) => b.localDate.compareTo(a.localDate));
    return rows.firstOrNull;
  }

  void validate() {
    void require(bool condition, String message) { if (!condition) throw FormatException(message); }
    void ids(Iterable<String> values) {
      final seen = <String>{};
      for (final id in values) { require(id.isNotEmpty && id.length <= 128 && seen.add(id), '账本 ID 无效或重复'); }
    }
    bool date(String value) {
      final parsed = DateTime.tryParse(value);
      return parsed != null && parsed.year >= 1900 && parsed.year <= 2100 &&
        dateKey(parsed) == value && value.compareTo(dateKey(DateTime.now())) <= 0;
    }
    bool stamp(String value) => DateTime.tryParse(value) != null;
    ids(accounts.map((a) => a.id)); ids(entries.map((e) => e.id)); ids(snapshots.map((s) => s.id));
    require(count <= 20000, '账本条目超过 20000 条');
    final months = <String>{};
    for (final b in budgets) {
      b.validate();
      require(months.add(b.month), '同一月份只能设置一个总预算');
    }
    final names = <String>{};
    for (final a in accounts) {
      require(a.name.trim().isNotEmpty && a.name.length <= 40 && names.add(a.name.trim().toLowerCase()), '账户名称为空、过长或重复');
      require(a.currency == 'CNY', '本版本仅支持人民币账户');
      require(date(a.openingDate), '期初日期无效或晚于今天');
      require(a.openingMinor.abs() <= maxMoneyMinor, '期初余额超出范围');
    }
    final byId = {for (final a in accounts) a.id: a};
    void reference(String id, String localDate) {
      require(byId.containsKey(id), '流水或快照引用了不存在的账户');
      require(date(localDate) && localDate.compareTo(byId[id]!.openingDate) >= 0, '日期不能早于账户期初，也不能晚于今天');
    }
    for (final e in entries) {
      reference(e.accountId, e.localDate);
      require(e.amountMinor > 0 && e.amountMinor <= maxMoneyMinor, '流水金额必须大于零且不超出范围');
      require(e.direction.categories.contains(e.category), '流水分类无效');
      require(e.note.length <= 2000 && stamp(e.createdAt) && stamp(e.updatedAt), '流水备注或时间无效');
      if (e.direction == MoneyDirection.transfer) {
        require(e.destinationId != null && e.destinationId != e.accountId, '转账需要两个不同账户');
        reference(e.destinationId!, e.localDate);
      } else { require(e.destinationId == null, '收支不应包含转入账户'); }
    }
    final days = <String>{};
    for (final s in snapshots) {
      reference(s.accountId, s.localDate);
      require(days.add('${s.accountId}/${s.localDate}'), '同一账户同一天只保留一条快照，请编辑已有快照');
      require(s.balanceMinor.abs() <= maxMoneyMinor, '实测余额超出范围');
      require(s.note.length <= 2000 && stamp(s.createdAt) && stamp(s.updatedAt), '快照备注或时间无效');
    }
  }
}
