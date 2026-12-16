import 'package:flutter/material.dart';

import '../../domain/finance.dart';
import '../../domain/finance_analysis.dart';

class FinanceAnalysisView extends StatelessWidget {
  const FinanceAnalysisView({super.key, required this.data, required this.month,
    required this.onEditBudget, required this.onRemoveBudget, required this.onSelectMonth});
  final FinanceData data;
  final DateTime month;
  final VoidCallback onEditBudget, onRemoveBudget;
  final ValueChanged<DateTime> onSelectMonth;

  Widget _amount(BuildContext context, String label, int value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label),
      Text('¥ ${money(value)}', style: Theme.of(context).textTheme.titleLarge)]);
  Widget _card(List<Widget> children) => Card(child: Padding(padding: const EdgeInsets.all(16),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)));

  @override
  Widget build(BuildContext context) {
    final analysis = FinanceAnalysis(data);
    final key = financeMonth(month), current = analysis.summary(financeMonth(month));
    final previous = analysis.summary(financeMonth(DateTime(month.year, month.month - 1)));
    final categories = analysis.expenses(key), trend = analysis.trend(month);
    final budget = data.budget(key);
    final remaining = budget == null ? 0 : budget.amountMinor - current.expense;
    final colors = Theme.of(context).colorScheme;
    final largest = trend.fold<int>(0, (value, row) => [value, row.income, row.expense].reduce((a, b) => a > b ? a : b));
    final change = current.expense - previous.expense;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('全部账户 · 含归档账户历史。仅汇总已录入收支，转账、期初余额和余额快照不计入。'),
      const SizedBox(height: 12),
      _card([
        Wrap(spacing: 24, runSpacing: 16, children: [
          _amount(context, '本月收入', current.income), _amount(context, '本月支出', current.expense),
          _amount(context, '收支结余', current.net)]),
        const SizedBox(height: 12),
        Text(current.count == 0 ? '这个月尚无收支流水；零值不代表没有实际消费。' : '已录入 ${current.count} 笔收支。结余不等于账户余额。'),
        if (month.year > 1900 || month.month > 1) ...[
          const Divider(),
          Text('上月已录入支出 ¥ ${money(previous.expense)}'),
          Text('较上月${change < 0 ? '减少' : change > 0 ? '增加' : '变化'} ¥ ${money(change.abs())}'),
          const Text('按自然月内已录入数据比较；本月可能尚未结束，漏记也会影响比较。'),
        ],
      ]),
      const SizedBox(height: 12),
      _card([
        Text('月度支出预算', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        if (budget == null) const Text('本月未设置预算，可按需开启。') else ...[
          Text('预算 ¥ ${money(budget.amountMinor)} · 已用 ¥ ${money(current.expense)}'),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: (current.expense / budget.amountMinor).clamp(0.0, 1.0),
            color: remaining < 0 ? colors.error : colors.primary,
            semanticsLabel: '本月预算使用进度', semanticsValue: '已用 ${money(current.expense)} 元，预算 ${money(budget.amountMinor)} 元'),
          const SizedBox(height: 12),
          Text(remaining < 0 ? '已超支 ¥ ${money(-remaining)}' : remaining == 0 ? '预算刚好用完' : '剩余 ¥ ${money(remaining)}',
            style: TextStyle(color: remaining < 0 ? colors.error : null)),
        ],
        Wrap(spacing: 8, children: [
          TextButton.icon(onPressed: onEditBudget, icon: const Icon(Icons.edit_outlined),
            label: Text(budget == null ? '设置本月预算' : '修改本月预算')),
          if (budget != null) TextButton(onPressed: onRemoveBudget, child: const Text('移除本月预算')),
        ]),
        const Text('预算逐月独立，不自动延续，不发送通知。'),
      ]),
      const SizedBox(height: 12),
      _card([
        Text('支出分类', style: Theme.of(context).textTheme.titleMedium),
        if (categories.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('本月暂无已录入支出。')),
        for (final c in categories) Padding(padding: const EdgeInsets.only(top: 16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, runSpacing: 4, children: [
              Text('${c.category} · ${c.count} 笔'), Text('¥ ${money(c.amountMinor)} · ${(c.amountMinor / current.expense * 100).toStringAsFixed(1)}%')]),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: c.amountMinor / current.expense, semanticsLabel: '${c.category}支出占比'),
          ])),
      ]),
      const SizedBox(height: 12),
      _card([
        Text('近六个月收支', style: Theme.of(context).textTheme.titleMedium),
        const Text('截至所选月份；点击月份查看该月分析。柱长使用相同金额刻度。'),
        for (final row in trend) Padding(padding: const EdgeInsets.only(top: 16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextButton(key: ValueKey('trend-${row.month}'), onPressed: () => onSelectMonth(DateTime.parse('${row.month}-01')),
              child: Text('${row.month}${row.month == key ? ' · 当前选择' : ''}')),
            Text('收入 ¥ ${money(row.income)}'),
            LinearProgressIndicator(value: largest == 0 ? 0 : row.income / largest, color: colors.primary,
              semanticsLabel: '${row.month}收入'),
            const SizedBox(height: 8),
            Text('支出 ¥ ${money(row.expense)}'),
            LinearProgressIndicator(value: largest == 0 ? 0 : row.expense / largest, color: colors.tertiary,
              semanticsLabel: '${row.month}支出'),
            if (row.count == 0) const Text('暂无收支流水'),
          ])),
      ]),
    ]);
  }
}
