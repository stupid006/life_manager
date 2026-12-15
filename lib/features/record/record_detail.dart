import 'package:flutter/material.dart';

import '../../domain/life_record.dart';
import '../../domain/task_schedule.dart';

enum RecordAction { edit, delete, toggleCompletion, changeWishStatus }

Future<RecordAction?> showRecordDetail(BuildContext context, LifeRecord record, {
  required bool allowPrivate,
}) async {
  if (record.isFinancial || (record.isPrivate && !allowPrivate)) return null;
  return showDialog<RecordAction>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(record.title),
      content: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${record.localDate} · ${record.kind.label}'),
          if (record.kind == RecordKind.task) Text(taskScheduleLabel(record)),
          if (record.details['next_id'] != null)
            const Text('已生成下一次；恢复或删除本条不影响下一次。'),
          if (record.isTaskCompleted)
            Text('完成于 ${DateTime.parse(record.details['completed_at'] as String).toLocal().toString().substring(0, 16)}'),
          if (record.kind == RecordKind.wish && record.wishStatus == WishStatus.fulfilled &&
              record.details['fulfilled_at'] is String &&
              DateTime.tryParse(record.details['fulfilled_at'] as String) != null)
            Text('实现于 ${DateTime.parse(record.details['fulfilled_at'] as String).toLocal().toString().substring(0, 16)}'),
          if (record.detailLabels.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [for (final label in record.detailLabels) Chip(label: Text(label))]),
          ],
          const SizedBox(height: 12),
          SelectableText(record.note.isEmpty ? '暂无备注' : record.note),
        ],
      )),
      actions: [
        if (record.kind == RecordKind.wish)
          TextButton.icon(
            onPressed: () => Navigator.pop(context, RecordAction.changeWishStatus),
            icon: const Icon(Icons.flag_outlined), label: const Text('更改愿望状态')),
        if (record.kind == RecordKind.task)
          TextButton.icon(
            onPressed: () => Navigator.pop(context, RecordAction.toggleCompletion),
            icon: Icon(record.isTaskCompleted ? Icons.undo : Icons.check),
            label: Text(record.isTaskCompleted ? '恢复待办' : '标记完成')),
        TextButton(onPressed: () => Navigator.pop(context, RecordAction.delete),
            child: Text('删除', style: TextStyle(color: Theme.of(context).colorScheme.error))),
        TextButton(onPressed: () => Navigator.pop(context, RecordAction.edit),
            child: const Text('编辑')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭')),
      ],
    ),
  );
}

Future<bool> confirmDelete(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这条记录？'),
        content: const Text('删除后无法恢复，首页、日历和回顾将同步更新。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('确认删除')),
        ],
      ),
    ) ?? false;
