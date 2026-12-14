import 'package:flutter/material.dart';

import '../../core/date_utils.dart';
import '../../domain/life_record.dart';
import '../../shared/section_widgets.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, required this.records, required this.onAdd,
    required this.onOpen});
  final List<LifeRecord> records;
  final ValueChanged<DateTime> onAdd;
  final ValueChanged<LifeRecord> onOpen;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  DateTime _selected = DateTime.now();
  late DateTime _month = DateTime(_selected.year, _selected.month);
  RecordKind? _filter;

  void _move(int delta) => setState(() {
    _month = DateTime(_month.year, _month.month + delta);
    _selected = _month;
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final start = _month.weekday - 1;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final marked = widget.records.map((r) => r.localDate).toSet();
    final selectedRecords = widget.records.where((r) =>
        r.localDate == dateKey(_selected) &&
        (_filter == null || r.kind == _filter)).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Row(
          children: [
            IconButton(onPressed: () => _move(-1),
                tooltip: '上个月', icon: const Icon(Icons.chevron_left)),
            Expanded(child: Text('${_month.year}年${_month.month}月',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge)),
            IconButton(onPressed: () => _move(1),
                tooltip: '下个月', icon: const Icon(Icons.chevron_right)),
            TextButton(onPressed: () => setState(() {
              _selected = DateTime.now();
              _month = DateTime(_selected.year, _selected.month);
            }), child: const Text('今天')),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(
              children: [
                Row(children: [
                  for (final day in ['一','二','三','四','五','六','日'])
                    Expanded(child: Center(child: Text(day))),
                ]),
                const SizedBox(height: 8),
                for (var week = 0; week < (start + days + 6) ~/ 7; week++)
                  Row(children: [
                    for (var column = 0; column < 7; column++)
                      Expanded(child: _dayCell(
                        week * 7 + column - start + 1, days, marked, scheme,
                      )),
                  ]),
              ],
            ),
          ),
        ),
        SectionTitle(chineseDate(_selected), trailing: IconButton(
          tooltip: '添加当天记录',
          onPressed: () => widget.onAdd(_selected),
          icon: const Icon(Icons.add_circle_outline),
        )),
        Wrap(spacing: 6, children: [
          ChoiceChip(label: const Text('全部'), selected: _filter == null,
              onSelected: (_) => setState(() => _filter = null)),
          for (final kind in RecordKind.values)
            ChoiceChip(label: Text(kind.label), selected: _filter == kind,
                onSelected: (value) => setState(() => _filter = value ? kind : null)),
        ]),
        const SizedBox(height: 12),
        if (selectedRecords.isEmpty) EmptyCard(
          message: '这一天还没有记录。',
          action: '添加记录',
          onPressed: () => widget.onAdd(_selected),
        ),
        for (final record in selectedRecords) RecordTile(record, onOpen: widget.onOpen),
      ],
    );
  }

  Widget _dayCell(int day, int days, Set<String> marked, ColorScheme scheme) {
    if (day < 1 || day > days) return const SizedBox(height: 52);
    final date = DateTime(_month.year, _month.month, day);
    final selected = sameDay(date, _selected);
    return Semantics(
      label: chineseDate(date),
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => _selected = date),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : null,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$day', style: TextStyle(
                color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
              )),
              const SizedBox(height: 4),
              Container(
                width: 5, height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: marked.contains(dateKey(date))
                      ? scheme.primary : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
