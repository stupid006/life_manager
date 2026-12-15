import 'package:flutter/material.dart';

import '../../core/date_utils.dart';
import '../../domain/life_record.dart';
import '../../domain/workout_summary.dart';
import '../../shared/section_widgets.dart';

class WorkoutsPage extends StatefulWidget {
  const WorkoutsPage({super.key, required this.records, required this.onAdd, required this.onOpen});
  final List<LifeRecord> records;
  final VoidCallback onAdd;
  final ValueChanged<LifeRecord> onOpen;

  @override
  State<WorkoutsPage> createState() => _WorkoutsPageState();
}

class _WorkoutsPageState extends State<WorkoutsPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _exercise;

  void _move(int delta) => setState(() {
    _month = DateTime(_month.year, _month.month + delta);
    _exercise = null;
  });

  @override
  Widget build(BuildContext context) {
    final prefix = dateKey(_month).substring(0, 7);
    final summary = WorkoutSummary(widget.records.where((r) => r.localDate.startsWith(prefix)));
    final exercises = summary.exercises;
    final selected = exercises.values.any((group) => WorkoutSummary.exerciseKey(group.records.first) == _exercise)
        ? _exercise : null;
    final records = summary.records.where((r) => selected == null ||
      WorkoutSummary.exerciseKey(r) == selected).toList()
      ..sort((a, b) {
        final date = b.localDate.compareTo(a.localDate);
        return date == 0 ? b.createdAt.compareTo(a.createdAt) : date;
      });
    final theme = Theme.of(context);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
      Text('每一次练习，都有迹可循。', style: theme.textTheme.headlineSmall),
      const SizedBox(height: 12),
      Row(children: [
        IconButton(tooltip: '上个月', onPressed: () => _move(-1), icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text('${_month.year}年${_month.month}月', textAlign: TextAlign.center)),
        IconButton(tooltip: '下个月', onPressed: () => _move(1), icon: const Icon(Icons.chevron_right)),
        TextButton(onPressed: () => setState(() {
          _month = DateTime(DateTime.now().year, DateTime.now().month);
          _exercise = null;
        }), child: const Text('本月')),
      ]),
      Card(color: theme.colorScheme.secondaryContainer,
        child: Padding(padding: const EdgeInsets.all(20), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${summary.records.length} 条训练记录 · ${summary.days} 天',
              style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.onSecondaryContainer)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              Chip(label: Text('已记录 ${summary.sets} 组')),
              Chip(label: Text('训练量 ${WorkoutSummary.kilograms(summary.volumeGrams)} kg·次')),
            ]),
            const SizedBox(height: 8),
            Text('${summary.measured.length} 条记录有完整数据。训练量按重量 × 组数 × 每组次数计算，'
              '不含未填数据的记录，也不用于评价训练效果。',
              style: TextStyle(color: theme.colorScheme.onSecondaryContainer)),
          ],
        )),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(onPressed: widget.onAdd,
        icon: const Icon(Icons.add), label: const Text('记录训练')),
      if (exercises.isNotEmpty) ...[
        const SectionTitle('按动作查看'),
        Wrap(spacing: 8, runSpacing: 4, children: [
          ChoiceChip(label: const Text('全部动作'), selected: selected == null,
            onSelected: (_) => setState(() => _exercise = null)),
          for (final entry in exercises.entries)
            ChoiceChip(label: Text('${entry.key}（${entry.value.records.length}）'),
              selected: selected == WorkoutSummary.exerciseKey(entry.value.records.first),
              onSelected: (_) => setState(() => _exercise = WorkoutSummary.exerciseKey(entry.value.records.first))),
        ]),
      ],
      SectionTitle(selected == null ? '训练记录' : '所选动作记录'),
      if (records.isEmpty) const EmptyCard(message: '这个月还没有训练记录。文字记录也可以，不必填满所有数据。'),
      for (final record in records) Card(child: ListTile(
        leading: const Icon(Icons.fitness_center),
        title: Text(record.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text('${record.localDate}\n${record.detailLabels.isEmpty ? '仅文字记录' : record.detailLabels.join(' · ')}'),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => widget.onOpen(record),
      )),
    ]);
  }
}
