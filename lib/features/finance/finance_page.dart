import 'package:flutter/material.dart';

import '../../data/finance_store.dart';
import '../../domain/finance.dart';
import 'finance_editor.dart';
import 'budget_editor.dart';
import 'finance_analysis_view.dart';

class FinancePage extends StatefulWidget {
  const FinancePage({super.key, required this.store});
  final FinanceStore store;
  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  FinanceData _data = const FinanceData();
  bool _loading = true, _failed = false, _busy = false, _showArchived = false;
  int _section = 0;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _accountFilter;
  String _query = '';
  final _scroll = ScrollController();
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final data = await widget.store.readFinance();
      if (mounted) setState(() { _data = data; _loading = false; _failed = false; });
    } catch (_) {
      if (mounted) setState(() { _loading = false; _failed = true; });
    }
  }
  Future<void> _edit(FinanceEdit mode, {MoneyAccount? account, MoneyEntry? entry,
    BalanceSnapshot? snapshot, MoneyDirection? direction}) async {
    if (_busy) return;
    if (mode != FinanceEdit.account && _data.accounts.every((a) => a.archived)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请先添加或恢复一个账户。')));
      return;
    }
    final saved = await showFinanceEditor(context, store: widget.store, data: _data,
      mode: mode, account: account, entry: entry, snapshot: snapshot, direction: direction);
    if (saved == true && mounted) await _load();
  }
  Future<void> _delete({MoneyEntry? entry, BalanceSnapshot? snapshot}) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text(entry == null ? '删除这条余额快照？' : '删除这条流水？'),
      content: Text(entry == null ? '仅删除本次观察值，账面余额不变。' : '删除后重新计算账户账面余额；转账双方同步撤销。'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('确认删除'))]));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      if (entry != null) { await widget.store.deleteMoneyEntry(entry.id); }
      else { await widget.store.deleteSnapshot(snapshot!.id); }
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('删除失败，请重试。')));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _editBudget() async {
    if (_busy) return;
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => BudgetEditor(
      store: widget.store, month: _monthKey, budget: _data.budget(_monthKey))));
    if (saved == true && mounted) await _load();
  }

  Future<void> _removeBudget() async {
    if (_busy) return;
    final month = _monthKey;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: Text('移除 $month 的预算？'), content: const Text('只移除预算，收支流水和其他月份预算保留。'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('确认移除'))]));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try { await widget.store.deleteBudget(month); await _load(); }
    catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('预算移除失败，请重试。')));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  List<Widget> _analysis() => [_monthPicker(), FinanceAnalysisView(data: _data, month: _month,
    onEditBudget: _editBudget, onRemoveBudget: _removeBudget,
    onSelectMonth: (month) {
      setState(() => _month = month);
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    })];

  String get _monthKey => '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}';
  Widget _amount(String label, int value) => Column(crossAxisAlignment: CrossAxisAlignment.start,
    children: [Text(label), Text('¥ ${money(value)}', style: Theme.of(context).textTheme.titleLarge)]);
  Widget _monthPicker() => Row(children: [
    IconButton(tooltip: '账本上个月', onPressed: _month.year <= 1900 && _month.month == 1 ? null :
      () => setState(() => _month = DateTime(_month.year, _month.month - 1)), icon: const Icon(Icons.chevron_left)),
    Expanded(child: Center(child: Text('$_monthKey${_section == 0 ? ' · 全部账户' : ''}', style: Theme.of(context).textTheme.titleMedium))),
    IconButton(tooltip: '账本下个月', onPressed: _month.year == DateTime.now().year && _month.month == DateTime.now().month
      ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)), icon: const Icon(Icons.chevron_right)),
  ]);

  List<Widget> _overview() {
    final active = _data.accounts.where((a) => !a.archived);
    return [
      Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          _amount('未归档账户账面合计', active.fold(0, (sum, a) => sum + _data.balance(a.id))),
          const SizedBox(height: 8), const Text('按期初余额和已录入流水计算，不代表银行实时余额。'),
        ]))),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: () => _edit(FinanceEdit.entry), icon: const Icon(Icons.add), label: const Text('记一笔')),
        OutlinedButton.icon(onPressed: () => _edit(FinanceEdit.snapshot), icon: const Icon(Icons.camera_alt_outlined), label: const Text('记余额快照')),
        TextButton.icon(onPressed: () => _edit(FinanceEdit.account), icon: const Icon(Icons.account_balance_outlined), label: const Text('添加账户')),
      ]),
      _monthPicker(),
      Wrap(spacing: 28, runSpacing: 16, children: [
        _amount('月收入', _data.monthlyTotal(_monthKey, MoneyDirection.income)),
        _amount('月支出', _data.monthlyTotal(_monthKey, MoneyDirection.expense)),
      ]),
      const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('转账不计入收支。可以只定期记快照，不必逐笔记账。')),
      SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('显示归档账户'),
        value: _showArchived, onChanged: (value) => setState(() => _showArchived = value)),
      if (_data.accounts.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('添加第一个账户，开始记录。')),
      for (final account in _data.accounts.where((a) => _showArchived || !a.archived))
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text('${account.name}${account.archived ? '（归档）' : ''}',
              style: Theme.of(context).textTheme.titleMedium)),
              IconButton(tooltip: '编辑账户 ${account.name}', onPressed: () => _edit(FinanceEdit.account, account: account),
                icon: const Icon(Icons.edit_outlined))]),
            Text('账面余额 ¥ ${money(_data.balance(account.id))}'),
            Text('期初 ${account.openingDate} · ¥ ${money(account.openingMinor)}'),
            if (_data.latestSnapshot(account.id) case final snapshot?) ...[
              const Divider(),
              Text('最近实测 ¥ ${money(snapshot.balanceMinor)} · ${snapshot.localDate}'),
              Text('与当日账面差额 ¥ ${money(snapshot.balanceMinor - _data.balance(account.id, throughDate: snapshot.localDate))}'),
            ],
          ]))),
    ];
  }

  List<Widget> _filters() => [
    DropdownButtonFormField<String>(key: ValueKey('finance-filter-$_section'), value: _accountFilter, isExpanded: true,
      decoration: const InputDecoration(labelText: '账户筛选'), hint: const Text('全部账户'),
      items: [const DropdownMenuItem<String>(value: null, child: Text('全部账户')),
        for (final a in _data.accounts) DropdownMenuItem(value: a.id, child: Text(a.name, overflow: TextOverflow.ellipsis))],
      onChanged: (value) => setState(() => _accountFilter = value)),
    const SizedBox(height: 12),
    TextField(key: ValueKey('finance-search-$_section'), decoration: InputDecoration(labelText: _section == 1 ? '搜索备注或分类' : '搜索快照备注', prefixIcon: const Icon(Icons.search)),
      onChanged: (value) => setState(() => _query = value.trim().toLowerCase())),
    const SizedBox(height: 12),
  ];

  List<Widget> _entries() {
    final rows = _data.entries.where((e) => e.localDate.startsWith(_monthKey) &&
      (_accountFilter == null || e.accountId == _accountFilter || e.destinationId == _accountFilter) &&
      '${e.category} ${e.note}'.toLowerCase().contains(_query)).toList()
      ..sort((a, b) => b.localDate.compareTo(a.localDate));
    return [
      FilledButton.icon(onPressed: () => _edit(FinanceEdit.entry), icon: const Icon(Icons.add), label: const Text('新增流水')),
      _monthPicker(), ..._filters(),
      if (rows.isEmpty) const Text('本月没有匹配的流水。'),
      for (final e in rows) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${e.direction.label} · ¥ ${money(e.amountMinor)}', style: Theme.of(context).textTheme.titleMedium),
          Text('${_data.account(e.accountId).name}${e.destinationId == null ? '' : ' → ${_data.account(e.destinationId!).name}'}'),
          Text('${e.localDate} · ${e.category}'),
          if (e.note.isNotEmpty) Text(e.note),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => _edit(FinanceEdit.entry, entry: e), child: const Text('编辑流水')),
            TextButton(onPressed: () => _delete(entry: e), child: const Text('删除流水')),
          ]),
        ]))),
    ];
  }

  List<Widget> _snapshots() {
    final rows = _data.snapshots.where((s) => (_accountFilter == null || s.accountId == _accountFilter) &&
      s.note.toLowerCase().contains(_query)).toList()..sort((a, b) => b.localDate.compareTo(a.localDate));
    return [
      FilledButton.icon(onPressed: () => _edit(FinanceEdit.snapshot), icon: const Icon(Icons.add), label: const Text('新增余额快照')),
      const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('全部日期的实际余额记录；不自动调整账面余额。')),
      ..._filters(),
      if (rows.isEmpty) const Text('还没有匹配的余额快照。'),
      for (final s in rows) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${_data.account(s.accountId).name} · ¥ ${money(s.balanceMinor)}', style: Theme.of(context).textTheme.titleMedium),
          Text('${s.localDate} · 实测余额'),
          Text('与当日账面差额 ¥ ${money(s.balanceMinor - _data.balance(s.accountId, throughDate: s.localDate))}'),
          if (s.note.isNotEmpty) Text(s.note),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => _edit(FinanceEdit.snapshot, snapshot: s), child: const Text('编辑快照')),
            TextButton(onPressed: () => _delete(snapshot: s), child: const Text('删除快照')),
          ]),
        ]))),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('财务账本')),
    body: SafeArea(child: _loading ? const Center(child: CircularProgressIndicator()) : _failed
      ? Center(child: TextButton(onPressed: _load, child: const Text('账本读取失败，点击重试')))
      : AbsorbPointer(absorbing: _busy, child: ListView(controller: _scroll, padding: const EdgeInsets.all(20), children: [
        Wrap(spacing: 8, children: [for (final (index, label) in ['账户总览', '收支流水', '余额快照', '分析与预算'].indexed)
          ChoiceChip(label: Text(label), selected: _section == index,
            onSelected: (_) {
              if (_section != index) setState(() { _section = index; _query = ''; _accountFilter = null; });
            })]),
        const SizedBox(height: 16),
        ...switch (_section) { 0 => _overview(), 1 => _entries(), 2 => _snapshots(), _ => _analysis() },
        if (_busy) const LinearProgressIndicator(),
      ]))),
  );
}
