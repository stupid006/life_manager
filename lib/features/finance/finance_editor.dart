import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/date_utils.dart';
import '../../data/finance_store.dart';
import '../../domain/finance.dart';

enum FinanceEdit { account, entry, snapshot }

Future<bool?> showFinanceEditor(BuildContext context, {required FinanceStore store,
  required FinanceData data, required FinanceEdit mode, MoneyAccount? account,
  MoneyEntry? entry, BalanceSnapshot? snapshot, MoneyDirection? direction}) =>
  Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => FinanceEditor(
    store: store, data: data, mode: mode, account: account, entry: entry,
    snapshot: snapshot, direction: direction)));

class FinanceEditor extends StatefulWidget {
  const FinanceEditor({super.key, required this.store, required this.data, required this.mode,
    this.account, this.entry, this.snapshot, this.direction});
  final FinanceStore store;
  final FinanceData data;
  final FinanceEdit mode;
  final MoneyAccount? account;
  final MoneyEntry? entry;
  final BalanceSnapshot? snapshot;
  final MoneyDirection? direction;
  @override
  State<FinanceEditor> createState() => _FinanceEditorState();
}

class _FinanceEditorState extends State<FinanceEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.account?.name);
  late final _amount = TextEditingController(text: switch (widget.mode) {
    FinanceEdit.account => money(widget.account?.openingMinor ?? 0),
    FinanceEdit.entry => widget.entry == null ? '' : money(widget.entry!.amountMinor),
    FinanceEdit.snapshot => widget.snapshot == null ? '' : money(widget.snapshot!.balanceMinor),
  });
  late final _note = TextEditingController(text: widget.entry?.note ?? widget.snapshot?.note);
  late DateTime _date = DateTime.parse(widget.account?.openingDate ?? widget.entry?.localDate ??
    widget.snapshot?.localDate ?? dateKey(DateTime.now()));
  late MoneyDirection _direction = widget.entry?.direction ?? widget.direction ?? MoneyDirection.expense;
  late String _category = widget.entry?.category ?? _direction.categories.first;
  late String? _account = widget.entry?.accountId ?? widget.snapshot?.accountId ??
    widget.data.accounts.where((a) => !a.archived).firstOrNull?.id;
  late String? _destination = widget.entry?.destinationId;
  late bool _archived = widget.account?.archived ?? false;
  bool _saving = false, _dirty = false, _closing = false;
  String? _error;

  @override
  void dispose() { _name.dispose(); _amount.dispose(); _note.dispose(); super.dispose(); }
  void _change(VoidCallback callback) => setState(() { callback(); _dirty = true; _error = null; });
  Future<void> _close() async {
    if (_saving || _closing) return;
    if (!_dirty) { Navigator.pop(context); return; }
    _closing = true;
    final discard = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('放弃未保存的修改？'), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('继续编辑')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('放弃')),
      ]));
    _closing = false;
    if (discard == true && mounted) Navigator.pop(context);
  }
  Future<void> _pickDate() async {
    final date = await showDatePicker(context: context, initialDate: _date,
      firstDate: DateTime(1900), lastDate: DateTime.now());
    if (date != null && mounted) _change(() => _date = date);
  }
  Widget _accounts({bool destination = false}) => DropdownButtonFormField<String>(
    key: ValueKey(destination ? 'finance-destination' : 'finance-account'),
    value: destination ? _destination : _account, isExpanded: true,
    decoration: InputDecoration(labelText: destination ? '转入账户' : _direction == MoneyDirection.transfer &&
      widget.mode == FinanceEdit.entry ? '转出账户' : '账户'),
    items: [for (final a in widget.data.accounts)
      DropdownMenuItem(value: a.id, child: Text('${a.name}${a.archived ? '（已归档）' : ''}', overflow: TextOverflow.ellipsis))],
    onChanged: _saving ? null : (id) => _change(() { if (destination) { _destination = id; } else { _account = id; } }),
    validator: (value) => value == null ? '请选择账户' : null,
  );

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final amount = parseMoney(_amount.text, signed: widget.mode != FinanceEdit.entry)!;
    final stamp = DateTime.now().toUtc().toIso8601String();
    setState(() { _saving = true; _error = null; });
    try {
      switch (widget.mode) {
        case FinanceEdit.account:
          await widget.store.saveAccount(MoneyAccount(id: widget.account?.id ?? const Uuid().v4(),
            name: _name.text.trim(), openingDate: dateKey(_date), openingMinor: amount, archived: _archived));
        case FinanceEdit.entry:
          await widget.store.saveMoneyEntry(MoneyEntry(id: widget.entry?.id ?? const Uuid().v4(),
            direction: _direction, accountId: _account!, destinationId: _direction == MoneyDirection.transfer ? _destination : null,
            localDate: dateKey(_date), amountMinor: amount, category: _category, note: _note.text.trim(),
            createdAt: widget.entry?.createdAt ?? stamp, updatedAt: stamp));
        case FinanceEdit.snapshot:
          await widget.store.saveSnapshot(BalanceSnapshot(id: widget.snapshot?.id ?? const Uuid().v4(),
            accountId: _account!, localDate: dateKey(_date), balanceMinor: amount, note: _note.text.trim(),
            createdAt: widget.snapshot?.createdAt ?? stamp, updatedAt: stamp));
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is FormatException ? e.message : '保存失败，输入已保留，请重试。';
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_error!)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAccount = widget.mode == FinanceEdit.account;
    final isEntry = widget.mode == FinanceEdit.entry;
    return PopScope(canPop: false, onPopInvokedWithResult: (didPop, result) { if (!didPop) _close(); },
      child: Scaffold(appBar: AppBar(
        leading: IconButton(tooltip: '关闭账本编辑', onPressed: _saving ? null : _close, icon: const Icon(Icons.close)),
        title: Text(isAccount ? '账户设置' : isEntry ? '记录流水' : '余额快照'),
        actions: [TextButton(onPressed: _saving ? null : _save, child: Text(_saving ? '保存中…' : '保存账本'))]),
      body: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(20),
        child: Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_error != null) ...[
            Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            const SizedBox(height: 16),
          ],
          if (isAccount) ...[
            TextFormField(key: const ValueKey('account-name'), controller: _name, enabled: !_saving,
              maxLength: 40, decoration: const InputDecoration(labelText: '账户名称', hintText: '例如：工资卡、微信、现金'),
              onChanged: (_) => _change(() {}), validator: (value) => value!.trim().isEmpty ? '请输入账户名称' : null),
            const Text('币种：人民币 CNY。期初余额是开始记录当天的流水发生前余额，可为负数。'),
          ],
          if (isEntry) ...[
            Wrap(spacing: 8, children: [for (final d in MoneyDirection.values)
              ChoiceChip(label: Text(d.label), selected: d == _direction,
                onSelected: _saving ? null : (_) => _change(() { _direction = d; _category = d.categories.first; }))]),
            const SizedBox(height: 16),
          ],
          if (!isAccount) ...[
            _accounts(), const SizedBox(height: 16),
            if (isEntry && _direction == MoneyDirection.transfer) ...[
              _accounts(destination: true), const SizedBox(height: 16),
              const Text('转账只改变两个账户余额，不计入收入和支出。'),
            ],
          ],
          const SizedBox(height: 16),
          TextFormField(key: const ValueKey('finance-amount'), controller: _amount, enabled: !_saving,
            keyboardType: TextInputType.numberWithOptions(decimal: true, signed: !isEntry),
            decoration: InputDecoration(labelText: isAccount ? '期初余额（元）' : isEntry ? '金额（元）' : '实际余额（元）'),
            onChanged: (_) => _change(() {}), validator: (value) {
              final amount = parseMoney(value ?? '', signed: !isEntry);
              return amount == null || (isEntry && amount <= 0) ? '请输入有效金额，最多两位小数${isEntry ? '且大于零' : ''}' : null;
            }),
          const SizedBox(height: 16),
          ListTile(contentPadding: EdgeInsets.zero, title: Text(isAccount ? '期初日期' : '发生日期'),
            subtitle: Text(dateKey(_date)), trailing: const Icon(Icons.calendar_today_outlined),
            onTap: _saving ? null : _pickDate),
          if (isEntry && _direction != MoneyDirection.transfer) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(key: ValueKey(_direction), value: _category,
              decoration: const InputDecoration(labelText: '分类'),
              items: [for (final c in _direction.categories) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: _saving ? null : (value) => _change(() => _category = value!)),
          ],
          if (!isAccount) ...[
            const SizedBox(height: 20),
            TextFormField(key: const ValueKey('finance-note'), controller: _note, enabled: !_saving,
              minLines: 2, maxLines: 5, maxLength: 2000,
              decoration: const InputDecoration(labelText: '备注（选填）'), onChanged: (_) => _change(() {})),
          ],
          if (widget.mode == FinanceEdit.snapshot)
            const Text('记录查询到的真实余额，只做观察，不改变账面余额或收支。每个账户每天一条，可修改。'),
          if (isAccount && widget.account != null)
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('归档账户'),
              subtitle: const Text('保留历史流水，归档期间不能新增或修改该账户的流水与快照。'),
              value: _archived, onChanged: _saving ? null : (value) => _change(() => _archived = value)),
          ],
        )),
      )),
    ));
  }
}
