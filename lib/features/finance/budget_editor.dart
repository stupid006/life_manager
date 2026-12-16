import 'package:flutter/material.dart';

import '../../data/finance_store.dart';
import '../../domain/finance.dart';

class BudgetEditor extends StatefulWidget {
  const BudgetEditor({super.key, required this.store, required this.month, this.budget});
  final FinanceStore store;
  final String month;
  final MonthlyBudget? budget;
  @override
  State<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<BudgetEditor> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.budget == null ? '' : money(widget.budget!.amountMinor));
  bool _busy = false, _dirty = false, _closing = false;
  String? _error;
  @override
  void dispose() { _amount.dispose(); super.dispose(); }
  Future<void> _close() async {
    if (_busy || _closing) return;
    if (!_dirty) { Navigator.pop(context); return; }
    _closing = true;
    final discard = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('放弃未保存的预算？'), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('继续编辑')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('放弃'))]));
    _closing = false;
    if (discard == true && mounted) Navigator.pop(context);
  }
  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; });
    try {
      await widget.store.saveBudget(MonthlyBudget(month: widget.month, amountMinor: parseMoney(_amount.text)!));
      if (mounted) { Navigator.pop(context, true); }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is FormatException ? e.message : '保存失败，输入已保留，请重试。';
        });
      }
    }
  }
  @override
  Widget build(BuildContext context) => PopScope(canPop: false,
    onPopInvokedWithResult: (didPop, result) { if (!didPop) _close(); },
    child: Scaffold(appBar: AppBar(title: const Text('月度支出预算'),
      leading: IconButton(tooltip: '关闭预算编辑', onPressed: _busy ? null : _close, icon: const Icon(Icons.close)),
      actions: [TextButton(onPressed: _busy ? null : _save, child: Text(_busy ? '保存中…' : '保存预算'))]),
      body: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(20),
        child: Form(key: _form, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.month, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          const Text('只对这个月生效，统计全部账户的已录入支出（含归档账户）。转账和余额快照不占预算，不自动延续到下个月。'),
          const SizedBox(height: 24),
          TextFormField(key: const ValueKey('budget-amount'), controller: _amount, enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: '预算金额（元）'),
            onChanged: (_) => setState(() { _dirty = true; _error = null; }),
            validator: (text) {
              final amount = parseMoney(text ?? '');
              return amount == null || amount <= 0 ? '请输入大于零的金额，最多两位小数' : null;
            }),
          const SizedBox(height: 16),
          const Text('预算是可选的。这里只显示进度，不发送通知，也不会限制记账。'),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 16),
            child: Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)))),
        ]))),
      ),
    ));
}
