import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../domain/life_record.dart';
import '../../domain/task_schedule.dart';

Future<void> showRecordEditor(
  BuildContext context, {
  RecordKind? initialKind,
  DateTime? initialDate,
  LifeRecord? existing,
  VoidCallback? onFinance,
  required Future<void> Function(LifeRecord) onSave,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (context) => RecordEditor(
      initialKind: initialKind, initialDate: initialDate,
      existing: existing, onSave: onSave, onFinance: onFinance,
    ),
  ),
);

class RecordEditor extends StatefulWidget {
  const RecordEditor({super.key, this.initialKind, this.initialDate,
    this.existing, required this.onSave, this.onFinance});
  final RecordKind? initialKind;
  final DateTime? initialDate;
  final LifeRecord? existing;
  final VoidCallback? onFinance;
  final Future<void> Function(LifeRecord) onSave;

  @override
  State<RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<RecordEditor> {
  final _form = GlobalKey<FormState>();
  late RecordKind _kind = widget.existing?.kind ?? widget.initialKind ?? RecordKind.diary;
  late DateTime _date = widget.existing == null
      ? widget.initialDate ?? DateTime.now()
      : DateTime.parse(widget.existing!.localDate);
  late bool _private = widget.existing?.isPrivate ?? false;
  late final _title = TextEditingController(text:
    widget.existing?.details['auto_title'] == true ? '' : widget.existing?.title);
  late final _note = TextEditingController(text: widget.existing?.note);
  late final _weight = TextEditingController(text: _oldWeight());
  late final _sets = TextEditingController(text: widget.existing?.details['sets']?.toString());
  late final _reps = TextEditingController(text: widget.existing?.details['reps']?.toString());
  late String? _mood = widget.existing?.details['mood'] as String?;
  late String _priority = widget.existing?.details['priority'] as String? ?? '普通';
  late String _category = widget.existing?.details['category'] as String? ?? '生活';
  late bool _showTitle = _title.text.isNotEmpty;
  late TaskRepeat _repeat = widget.existing?.repeat ?? TaskRepeat.none;
  late bool _remind = widget.existing?.reminderMinute != null;
  late TimeOfDay _reminderTime = TimeOfDay(
    hour: (widget.existing?.reminderMinute ?? 540) ~/ 60,
    minute: (widget.existing?.reminderMinute ?? 540) % 60);
  bool _dirty = false;
  bool _saving = false;
  bool _closing = false;
  String? _error;

  static const _moods = {'开心':'😄','平静':'😌','一般':'😐','低落':'😔','疲惫':'😫'};

  String _oldWeight() {
    final grams = widget.existing?.details['weight_grams'];
    return grams is int ? (grams / 1000).toString() : '';
  }

  @override
  void dispose() {
    for (final controller in [_title, _note, _weight, _sets, _reps]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _change(VoidCallback update) => setState(() {
    update();
    _dirty = true;
    _error = null;
  });

  Future<void> _close() async {
    if (_saving || _closing) return;
    if (!_dirty) {
      Navigator.pop(context);
      return;
    }
    _closing = true;
    final discard = await showDialog<bool>(context: context, builder: (context) =>
      AlertDialog(title: const Text('放弃未保存的记录？'),
        content: const Text('本次修改还没有保存。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('继续记录')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('放弃')),
        ],
      ));
    _closing = false;
    if (discard == true && mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  Future<void> _pickDate() async {
    final value = await showDatePicker(context: context, initialDate: _date,
      firstDate: DateTime(1900), lastDate: DateTime(2100, 12, 31));
    if (value != null && mounted) _change(() => _date = value);
  }

  bool get _hasWorkoutMetrics =>
      [_weight, _sets, _reps].any((controller) => controller.text.trim().isNotEmpty);

  int? _grams() {
    final text = _weight.text.trim();
    if (!RegExp(r'^\d{1,4}(\.\d{1,3})?$').hasMatch(text)) return null;
    final parts = text.split('.');
    return int.parse(parts[0]) * 1000 +
        (parts.length == 2 ? int.parse(parts[1].padRight(3, '0')) : 0);
  }

  String? _positiveInt(String? input) {
    if (!_hasWorkoutMetrics) return null;
    final value = int.tryParse(input?.trim() ?? '');
    return value == null || value < 1 || value > 999 ? '1–999' : null;
  }

  String _summary(String text) {
    final first = text.trim().split(RegExp(r'\s*\n\s*')).first;
    final runes = first.runes;
    return runes.length > 32 ? '${String.fromCharCodes(runes.take(32))}…' : first;
  }

  Future<void> _save() async {
    if (_saving || _kind == RecordKind.finance ||
        !_form.currentState!.validate()) {
      return;
    }
    final title = _title.text.trim();
    final note = _note.text.trim();
    final autoTitle = _kind == RecordKind.diary && (!_showTitle || title.isEmpty);
    if (_kind == RecordKind.diary && note.isEmpty && (autoTitle || title.isEmpty)) {
      setState(() => _error = '写下一点内容，再保存吧。');
      return;
    }
    if (_kind != RecordKind.diary && title.isEmpty) {
      setState(() => _error = '请填写记录事项。');
      return;
    }
    if (_kind == RecordKind.task && _remind && widget.existing?.isTaskCompleted != true &&
        !DateTime(_date.year, _date.month, _date.day, _reminderTime.hour,
          _reminderTime.minute).isAfter(DateTime.now())) {
      setState(() => _error = '提醒时间已经过去，请修改日期或时间，也可以关闭提醒。');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_error!)));
      return;
    }
    final details = <String, Object?>{
      if (_kind == RecordKind.diary) ...{
        'auto_title': autoTitle,
        if (_mood != null) 'mood': _mood,
      },
      if (_kind == RecordKind.workout && _hasWorkoutMetrics) ...{
        'weight_grams': _grams()!,
        'sets': int.parse(_sets.text.trim()),
        'reps': int.parse(_reps.text.trim()),
      },
      if (_kind == RecordKind.task) ...{
        'priority': _priority,
        'repeat': _repeat.name,
        'repeat_day': widget.existing?.localDate ==
            '${_date.year.toString().padLeft(4, '0')}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}' &&
            widget.existing?.repeat == _repeat
            ? widget.existing?.details['repeat_day'] ?? _date.day : _date.day,
        if (_remind) 'reminder_minute': _reminderTime.hour * 60 + _reminderTime.minute,
      },
      if (_kind == RecordKind.wish) 'category': _category,
    };
    setState(() { _saving = true; _error = null; });
    try {
      final existing = widget.existing;
      final displayTitle = autoTitle ? _summary(note) : title;
      await widget.onSave(existing == null ? LifeRecord.create(
        id: const Uuid().v4(), kind: _kind, date: _date, title: displayTitle,
        note: note, private: _private, details: details,
      ) : existing.edit(kind: _kind, date: _date, title: displayTitle,
        note: note, private: _private, details: details));
      if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '保存失败，输入已保留，请重试。';
          _saving = false;
        });
      }
    }
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _text({required TextEditingController controller, required String hint,
    required String keyName, int lines = 1, bool requiredValue = false,
    bool borderless = false}) => TextFormField(
      key: ValueKey(keyName), controller: controller, enabled: !_saving,
      minLines: lines, maxLines: lines == 1 ? 1 : null,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        hintText: hint,
        border: borderless ? InputBorder.none : null,
        enabledBorder: borderless ? InputBorder.none : null,
        focusedBorder: borderless ? InputBorder.none : null,
      ),
      onChanged: (_) => _change(() {}),
      validator: requiredValue ? (value) =>
        (value ?? '').trim().isEmpty ? '请填写此项' : null : null,
    );

  Widget _number(TextEditingController controller, String label, String keyName,
      {bool weight = false}) => Expanded(child: TextFormField(
    key: ValueKey(keyName), controller: controller, enabled: !_saving,
    keyboardType: TextInputType.numberWithOptions(decimal: weight),
    decoration: InputDecoration(labelText: label),
    onChanged: (_) => _change(() {}),
    validator: weight ? (_) => _hasWorkoutMetrics && _grams() == null
        ? '有效重量' : null : _positiveInt,
  ));

  Widget _choices(List<String> options, String selected, ValueChanged<String> change) =>
    Wrap(spacing: 8, runSpacing: 4, children: [
      for (final option in options)
        ChoiceChip(label: Text(option), selected: selected == option,
          onSelected: _saving ? null : (_) => _change(() => change(option))),
    ]);

  List<Widget> _diary() {
    final theme = Theme.of(context);
    return [
      Text('今天过得怎么样？', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final entry in _moods.entries)
          ChoiceChip(
            label: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(entry.value, style: const TextStyle(fontSize: 23)),
              Text(entry.key),
            ]),
            selected: _mood == entry.key,
            onSelected: _saving ? null : (selected) =>
                _change(() => _mood = selected ? entry.key : null),
            labelPadding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
          ),
      ]),
      const SizedBox(height: 18),
      if (_showTitle)
        _text(controller: _title, hint: '给这一天起个名字（选填）', keyName: 'record-title',
          borderless: true),
      if (!_showTitle)
        Align(alignment: Alignment.centerLeft, child: TextButton.icon(
          onPressed: _saving ? null : () => _change(() => _showTitle = true),
          icon: const Icon(Icons.add), label: const Text('添加标题（选填）'),
        )),
      Card(
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _text(controller: _note, hint: '今天发生了什么？随便写点什么吧……',
                keyName: 'record-note', lines: 7, borderless: true),
            Text('${_note.text.runes.length} 字', style: theme.textTheme.bodySmall),
          ],
        )),
      ),
    ];
  }

  List<Widget> _specific() => switch (_kind) {
    RecordKind.diary => _diary(),
    RecordKind.workout => [
      _label('今天练了什么？'),
      _text(controller: _title, hint: '例如：卧推', keyName: 'record-title', requiredValue: true),
      const SizedBox(height: 18),
      _label('训练数据（选填，填写时三项完整）'),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _number(_weight, '重量 kg', 'weight', weight: true),
        const SizedBox(width: 8),
        _number(_sets, '组数', 'sets'),
        const SizedBox(width: 8),
        _number(_reps, '次数/组', 'reps'),
      ]),
      const SizedBox(height: 18),
      _text(controller: _note, hint: '训练感受、动作表现……', keyName: 'record-note', lines: 4),
    ],
    RecordKind.task => [
      _label('准备做些什么？'),
      _text(controller: _title, hint: '输入待办事项', keyName: 'record-title', requiredValue: true),
      const SizedBox(height: 18),
      _label('优先级'),
      _choices(['普通', '重要'], _priority, (value) => _priority = value),
      const SizedBox(height: 18),
      _label('重复'),
      Wrap(spacing: 8, children: [
        for (final repeat in TaskRepeat.values)
          ChoiceChip(label: Text(repeat.label), selected: _repeat == repeat,
            onSelected: _saving ? null : (_) => _change(() => _repeat = repeat)),
      ]),
      if (_repeat != TaskRepeat.none)
        const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(
          '完成本次后生成下一次；逾期不堆积。每月遇到短月取月末，之后恢复原日期。')),
      SwitchListTile(
        key: const ValueKey('task-reminder'), contentPadding: EdgeInsets.zero,
        title: const Text('提醒我'), subtitle: Text(_remind ? '在计划当天提醒' : '不提醒'),
        value: _remind,
        onChanged: _saving ? null : (value) => _change(() => _remind = value),
      ),
      if (_remind) ...[
        ListTile(contentPadding: EdgeInsets.zero,
          title: const Text('提醒时间'), trailing: Text(_reminderTime.format(context)),
          onTap: _saving ? null : () async {
            final time = await showTimePicker(context: context, initialTime: _reminderTime);
            if (time != null && mounted) _change(() => _reminderTime = time);
          }),
        const Text('通知仅显示通用提示。系统省电可能延迟提醒；已完成计划不会通知。'),
        const SizedBox(height: 12),
      ],
      _text(controller: _note, hint: '补充说明（选填）', keyName: 'record-note', lines: 4),
    ],
    RecordKind.wish => [
      _label('有什么想实现的愿望？'),
      _text(controller: _title, hint: '想去的地方、想做的事……', keyName: 'record-title', lines: 3, requiredValue: true),
      const SizedBox(height: 18),
      _label('愿望分类'),
      _choices(['生活', '旅行', '成长', '其他'], _category, (value) => _category = value),
      const SizedBox(height: 18),
      _text(controller: _note, hint: '多写一点关于这个愿望（选填）', keyName: 'record-note', lines: 4),
    ],
    RecordKind.finance => [
      const SizedBox(height: 24),
      const Icon(Icons.account_balance_wallet_outlined, size: 48),
      const SizedBox(height: 12),
      Text('财务使用独立账本', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text('在独立账本中管理账户、收支、转账和余额快照。金额不会出现在首页。'),
      const SizedBox(height: 16),
      FilledButton(onPressed: widget.onFinance, child: const Text('打开财务账本')),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: '关闭记录', onPressed: _saving ? null : _close,
            icon: const Icon(Icons.close)),
          title: Text(widget.existing == null ? '记录生活' : '编辑记录'),
          actions: [
            Padding(padding: const EdgeInsets.only(right: 12), child: FilledButton(
              onPressed: _saving || _kind == RecordKind.finance ? null : _save,
              child: Text(_saving ? '保存中…' : '保存记录'),
            )),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Form(key: _form, child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_date.month}月${_date.day}日', style: theme.textTheme.headlineMedium),
                    Text('${_date.year}年 · 星期${['一','二','三','四','五','六','日'][_date.weekday - 1]}',
                      style: theme.textTheme.bodyMedium),
                  ])),
                  IconButton.filledTonal(tooltip: '修改日期', onPressed: _saving ? null : _pickDate,
                    icon: const Icon(Icons.calendar_today_outlined)),
                ]),
                const SizedBox(height: 20),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final kind in RecordKind.values)
                    Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Material(
                        color: _kind == kind ? theme.colorScheme.primaryContainer : theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: _saving ? null : () => _change(() => _kind = kind),
                          child: Semantics(selected: _kind == kind, button: true,
                            child: Padding(padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Column(children: [
                                Icon(kind.icon, color: _kind == kind ? theme.colorScheme.onPrimaryContainer : theme.colorScheme.onSurfaceVariant),
                                const SizedBox(height: 6),
                                Text(kind.label, style: theme.textTheme.labelMedium),
                              ]),
                            )),
                        ),
                      ),
                    )),
                ]),
                const SizedBox(height: 24),
                if (_error != null) ...[
                  Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  const SizedBox(height: 12),
                ],
                ..._specific(),
                if (_kind != RecordKind.finance) ...[
                  const SizedBox(height: 14),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.lock_outline),
                    title: Text(_kind == RecordKind.diary ? '私密日记' : '私密记录'),
                    subtitle: const Text('需设备验证查看 · 数据库尚未加密'),
                    value: _private,
                    onChanged: _saving ? null : (value) => _change(() => _private = value),
                  ),
                ],
              ],
            )),
          ),
        ),
      ),
    );
  }
}
