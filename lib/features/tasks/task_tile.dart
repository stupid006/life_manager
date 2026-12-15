import 'package:flutter/material.dart';

import '../../domain/life_record.dart';
import '../../domain/task_schedule.dart';

class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.record, required this.onOpen,
    required this.onToggle, required this.busy});

  final LifeRecord record;
  final ValueChanged<LifeRecord> onOpen;
  final ValueChanged<LifeRecord> onToggle;
  final bool busy;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: busy
          ? const SizedBox(width: 48, height: 48,
              child: Padding(padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2)))
          : Checkbox(
              key: ValueKey('task-check-${record.id}'),
              semanticLabel: '${record.isTaskCompleted ? '恢复待办' : '完成计划'}：${record.title}',
              value: record.isTaskCompleted,
              onChanged: (_) => onToggle(record),
            ),
      title: Text(record.title, maxLines: 2, overflow: TextOverflow.ellipsis,
        style: TextStyle(decoration:
          record.isTaskCompleted ? TextDecoration.lineThrough : null)),
      subtitle: Text('${record.localDate} · ${record.isTaskCompleted ? '已完成' : '待办'}'
          '${record.details['priority'] == '重要' ? ' · 重要' : ''}\n${taskScheduleLabel(record)}'),
      trailing: const Icon(Icons.chevron_right),
      onTap: busy ? null : () => onOpen(record),
    ),
  );
}
