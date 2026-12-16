import 'finance.dart';

String financeMonth(DateTime date) => '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

class CategoryTotal {
  const CategoryTotal(this.category, this.amountMinor, this.count);
  final String category;
  final int amountMinor, count;
}

class MonthSummary {
  const MonthSummary({required this.month, this.income = 0, this.expense = 0, this.count = 0});
  final String month;
  final int income, expense, count;
  int get net => income - expense;
}

/// Recorded flows only: opening balances, transfers and observations are excluded.
/// Archived accounts still contribute their historical income and expenses.
class FinanceAnalysis {
  FinanceAnalysis(FinanceData data) {
    for (final e in data.entries) {
      if (e.direction == MoneyDirection.transfer) continue;
      final month = e.localDate.substring(0, 7);
      final old = _months[month] ?? MonthSummary(month: month);
      _months[month] = MonthSummary(month: month, count: old.count + 1,
        income: old.income + (e.direction == MoneyDirection.income ? e.amountMinor : 0),
        expense: old.expense + (e.direction == MoneyDirection.expense ? e.amountMinor : 0));
      if (e.direction == MoneyDirection.expense) {
        final categories = _categories.putIfAbsent(month, () => {});
        final before = categories[e.category];
        categories[e.category] = CategoryTotal(e.category, (before?.amountMinor ?? 0) + e.amountMinor,
          (before?.count ?? 0) + 1);
      }
    }
  }
  final _months = <String, MonthSummary>{};
  final _categories = <String, Map<String, CategoryTotal>>{};
  MonthSummary summary(String month) => _months[month] ?? MonthSummary(month: month);
  List<CategoryTotal> expenses(String month) => (_categories[month]?.values.toList() ?? [])
    ..sort((a, b) {
      final byAmount = b.amountMinor.compareTo(a.amountMinor);
      return byAmount == 0 ? a.category.compareTo(b.category) : byAmount;
    });
  List<MonthSummary> trend(DateTime through) => [
    for (var offset = 5; offset >= 0; offset--)
      if (DateTime(through.year, through.month - offset).year >= 1900)
        summary(financeMonth(DateTime(through.year, through.month - offset))),
  ];
}
