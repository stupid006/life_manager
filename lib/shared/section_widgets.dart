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
  const RecordTile(this.record, {super.key});
  final LifeRecord record;

  @override
  Widget build(BuildContext context) {
    final hidden = record.isFinancial || record.isPrivate;
    return Card(
      child: ListTile(
        leading: Icon(record.kind.icon),
        title: Text(hidden ? record.kind.label : record.title),
        subtitle: Text(hidden
            ? '${record.localDate} · 内容已隐藏'
            : '${record.localDate} · ${record.kind.label}'),
        onTap: hidden ? null : () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(record.title),
            content: SingleChildScrollView(child: Text(
              record.note.isEmpty ? '暂无备注' : record.note,
            )),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context),
                  child: const Text('关闭')),
            ],
          ),
        ),
      ),
    );
  }
}
