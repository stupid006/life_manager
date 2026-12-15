import 'package:flutter/material.dart';

import '../../core/date_utils.dart';
import '../../domain/life_record.dart';
import '../../domain/task_queries.dart';
import '../../shared/section_widgets.dart';
import '../tasks/task_tile.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.records,
    required this.onAdd,
    required this.onFinance,
    required this.onOpen,
    required this.onTasks,
    required this.onToggleTask,
    required this.pendingTaskIds,
    required this.onWishes,
    required this.onWorkouts,
  });
  final List<LifeRecord> records;
  final ValueChanged<RecordKind> onAdd;
  final VoidCallback onFinance;
  final ValueChanged<LifeRecord> onOpen;
  final VoidCallback onTasks;
  final ValueChanged<LifeRecord> onToggleTask;
  final Set<String> pendingTaskIds;
  final VoidCallback onWishes;
  final VoidCallback onWorkouts;

  @override
  Widget build(BuildContext context) {
    final today = dateKey(DateTime.now());
    final visible = records.where((r) => !r.isFinancial && !r.isPrivate);
    final pending = publicTasks(records).where((r) => !r.isTaskCompleted);
    final tasks = pending.where((r) => r.localDate == today).toList();
    final earlier = pending.where((r) => r.localDate.compareTo(today) < 0).length;
    final recent = visible.take(5).toList();
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text(chineseDate(DateTime.now()), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 8),
        Text('今天，按自己的节奏来。', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 20),
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('今日计划', style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                )),
                const SizedBox(height: 12),
                Text(tasks.isEmpty ? '还没有安排，给自己留一点空间。'
                    : '今天还有 ${tasks.length} 条待办',
                    style: TextStyle(color: theme.colorScheme.onPrimaryContainer)),
                if (earlier > 0) Text('还有 $earlier 条之前的待办',
                    style: TextStyle(color: theme.colorScheme.onPrimaryContainer)),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: () => onAdd(RecordKind.task),
                  icon: const Icon(Icons.add),
                  label: const Text('添加计划'),
                ),
                TextButton(onPressed: onTasks, child: const Text('查看全部计划')),
              ],
            ),
          ),
        ),
        for (final task in tasks.take(3)) TaskTile(record: task, onOpen: onOpen,
          onToggle: onToggleTask, busy: pendingTaskIds.contains(task.id)),
        const SectionTitle('快捷入口'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in RecordKind.values)
              OutlinedButton.icon(
                onPressed: switch (kind) {
                  RecordKind.finance => onFinance,
                  RecordKind.wish => onWishes,
                  RecordKind.workout => onWorkouts,
                  RecordKind.task => onTasks,
                  RecordKind.diary => () => onAdd(kind),
                },
                icon: Icon(kind.icon),
                label: Text(kind == RecordKind.finance ? '财务' : kind.label),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
          ],
        ),
        const SectionTitle('最近生活记录'),
        if (recent.isEmpty) EmptyCard(
          message: '生活中的小事也值得记下来。',
          action: '写下第一条日记',
          onPressed: () => onAdd(RecordKind.diary),
        ),
        for (final record in recent) RecordTile(record, onOpen: onOpen),
      ],
    );
  }
}
