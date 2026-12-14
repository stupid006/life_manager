import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/date_utils.dart';
import '../../domain/life_record.dart';

Future<void> showRecordSheet(
  BuildContext context, {
  RecordKind? initialKind,
  DateTime? initialDate,
  LifeRecord? existing,
  required Future<void> Function(LifeRecord) onSave,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  isDismissible: false,
  enableDrag: false,
  builder: (context) => RecordSheet(
    initialKind: initialKind,
    initialDate: initialDate,
    existing: existing,
    onSave: onSave,
  ),
);

class RecordSheet extends StatefulWidget {
  const RecordSheet({super.key, this.initialKind, this.initialDate, this.existing,
    required this.onSave});
  final RecordKind? initialKind;
  final DateTime? initialDate;
  final LifeRecord? existing;
  final Future<void> Function(LifeRecord) onSave;

  @override
  State<RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<RecordSheet> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _note = TextEditingController(text: widget.existing?.note);
  late RecordKind _kind = widget.existing?.kind ?? widget.initialKind ?? RecordKind.diary;
  late DateTime _date = widget.existing == null
      ? widget.initialDate ?? DateTime.now()
      : DateTime.parse(widget.existing!.localDate);
  late bool _private = widget.existing?.isPrivate ?? false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _kind == RecordKind.finance ||
        !_form.currentState!.validate()) {
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final existing = widget.existing;
      await widget.onSave(existing == null ? LifeRecord.create(
        id: const Uuid().v4(),
        kind: _kind,
        date: _date,
        title: _title.text,
        note: _note.text,
        private: _private,
      ) : existing.edit(
        kind: _kind, date: _date, title: _title.text,
        note: _note.text, private: _private,
      ));
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '保存失败，输入已保留，请重试。';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(widget.existing == null ? '快速记录' : '编辑记录',
                    style: Theme.of(context).textTheme.headlineSmall)),
                IconButton(onPressed: _saving ? null : () => Navigator.pop(context),
                    tooltip: '关闭记录', icon: const Icon(Icons.close)),
              ]),
              Wrap(spacing: 8, children: [
                for (final kind in RecordKind.values)
                  ChoiceChip(
                    label: Text(kind.label),
                    selected: _kind == kind,
                    onSelected: _saving ? null : (_) => setState(() => _kind = kind),
                  ),
              ]),
              const SizedBox(height: 12),
              if (_kind == RecordKind.finance)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('财务模块将在后续版本开放，本版本不保存金额或账户。'),
                )
              else ...[
                OutlinedButton.icon(
                  onPressed: _saving ? null : () async {
                    final chosen = await showDatePicker(
                      context: context, initialDate: _date,
                      firstDate: DateTime(1900), lastDate: DateTime(2100, 12, 31),
                    );
                    if (chosen != null && mounted) setState(() => _date = chosen);
                  },
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: Text(chineseDate(_date)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _title,
                  enabled: !_saving,
                  decoration: const InputDecoration(labelText: '标题'),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? '请输入标题' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _note,
                  enabled: !_saving,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: '内容（可选）'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('私密记录'),
                  subtitle: const Text('隐藏于普通列表，需设备验证查看；数据库尚未加密'),
                  value: _private,
                  onChanged: _saving ? null : (value) => setState(() => _private = value),
                ),
                if (_error != null) Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? '保存中…' : '保存记录'),
                )),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
