import 'package:flutter/material.dart';

import '../../core/date_utils.dart';
import '../../domain/life_record.dart';
import '../../domain/task_queries.dart';
import '../../shared/section_widgets.dart';
import 'task_tile.dart';

enum TaskFilter { pending, completed, all }

class TasksPage extends StatefulWidget {
  const TasksPage({super.key, required this.records, required this.onOpen,
    required this.onToggle, required this.pendingIds, required this.onAdd});
  final List<LifeRecord> records;
  final ValueChanged<LifeRecord> onOpen;
  final ValueChanged<LifeRecord> onToggle;
  final Set<String> pendingIds;
  final VoidCallback onAdd;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  TaskFilter _filter = TaskFilter.pending;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final tasks = publicTasks(widget.records);
    final pending = tasks.where((record) => !record.isTaskCompleted).length;
    final query = _query.trim().toLowerCase();
    final results = tasks.where((record) =>
      (_filter == TaskFilter.all ||
        record.isTaskCompleted == (_filter == TaskFilter.completed)) &&
      '${record.title} ${record.note}'.toLowerCase().contains(query)).toList();
    final today = dateKey(DateTime.now());
    final groups = <String, List<LifeRecord>>{
      '之前的待办': results.where((r) => !r.isTaskCompleted && r.localDate.compareTo(today) < 0).toList(),
      '今天': results.where((r) => !r.isTaskCompleted && r.localDate == today).toList(),
      '接下来': results.where((r) => !r.isTaskCompleted && r.localDate.compareTo(today) > 0).toList(),
      '已完成': results.where((r) => r.isTaskCompleted).toList()
        ..sort((a, b) => (b.details['completed_at'] as String).compareTo(a.details['completed_at'] as String)),
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text('一件一件，慢慢来。', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text('$pending 条待办 · ${tasks.length - pending} 条已完成'),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: widget.onAdd,
          icon: const Icon(Icons.add), label: const Text('添加计划')),
        const SizedBox(height: 16),
        TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search),
            labelText: '搜索计划', hintText: '搜索所有日期的事项和备注'),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final entry in const {
            TaskFilter.pending: '待办', TaskFilter.completed: '已完成', TaskFilter.all: '全部',
          }.entries)
            ChoiceChip(key: ValueKey('task-filter-${entry.key.name}'),
              label: Text(entry.value), selected: _filter == entry.key,
              onSelected: (_) => setState(() => _filter = entry.key)),
        ]),
        if (results.isEmpty) Padding(
          padding: const EdgeInsets.only(top: 20),
          child: EmptyCard(message: query.isNotEmpty ? '没有找到匹配的计划。'
              : _filter == TaskFilter.pending ? '暂时没有待办，按自己的节奏安排就好。'
              : '这里还没有计划。'),
        ),
        for (final group in groups.entries.where((entry) => entry.value.isNotEmpty)) ...[
          SectionTitle('${group.key}（${group.value.length}）'),
          for (final record in group.value)
            TaskTile(record: record, onOpen: widget.onOpen,
              onToggle: widget.onToggle, busy: widget.pendingIds.contains(record.id)),
        ],
      ],
    );
  }
}
