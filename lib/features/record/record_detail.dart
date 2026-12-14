import 'package:flutter/material.dart';

import '../../domain/life_record.dart';

enum RecordAction { edit, delete }

Future<RecordAction?> showRecordDetail(BuildContext context, LifeRecord record) async {
  if (record.isFinancial) return null;
  if (record.isPrivate) {
    final reveal = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('查看私密记录？'),
        content: const Text('内容将在当前屏幕显示。私密标记不是密码保护。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('查看')),
        ],
      ),
    );
    if (reveal != true || !context.mounted) return null;
  }
  if (!context.mounted) return null;
  return showDialog<RecordAction>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(record.title),
      content: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${record.localDate} · ${record.kind.label}'),
          const SizedBox(height: 12),
          SelectableText(record.note.isEmpty ? '暂无备注' : record.note),
        ],
      )),
      actions: [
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
