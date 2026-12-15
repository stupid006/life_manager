import 'package:flutter/material.dart';

import '../domain/life_record.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 10),
    child: Row(
      children: [
        Expanded(child: Text(title,
            style: Theme.of(context).textTheme.titleLarge)),
        if (trailing != null) trailing!,
      ],
    ),
  );
}

class EmptyCard extends StatelessWidget {
  const EmptyCard({
    super.key,
    required this.message,
    this.action,
    this.onPressed,
  });
  final String message;
  final String? action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: Theme.of(context).textTheme.bodyLarge),
          if (action != null && onPressed != null)
            TextButton(onPressed: onPressed, child: Text(action!)),
        ],
      ),
    ),
  );
}

class RecordTile extends StatelessWidget {
  const RecordTile(this.record, {super.key, required this.onOpen});
  final LifeRecord record;
  final ValueChanged<LifeRecord> onOpen;

  @override
  Widget build(BuildContext context) {
    final hidden = record.isFinancial || record.isPrivate;
    return Card(
      child: ListTile(
        leading: Icon(record.isPrivate ? Icons.lock_outline : record.kind.icon),
        title: Text(hidden ? record.kind.label : record.title,
            maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(hidden
            ? '${record.localDate} · 内容已隐藏'
            : '${record.localDate} · ${record.kind.label}'
              '${record.kind == RecordKind.task ? (record.isTaskCompleted ? ' · 已完成' : ' · 待办') : ''}'
              '${record.kind == RecordKind.wish ? ' · ${record.wishStatus.label}' : ''}'),
        trailing: record.isFinancial ? null : const Icon(Icons.chevron_right),
        onTap: record.isFinancial ? null : () => onOpen(record),
      ),
    );
  }
}
