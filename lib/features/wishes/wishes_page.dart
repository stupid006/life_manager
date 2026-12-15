import 'package:flutter/material.dart';

import '../../domain/life_record.dart';
import '../../shared/section_widgets.dart';

class WishesPage extends StatefulWidget {
  const WishesPage({super.key, required this.records, required this.onAdd,
    required this.onOpen, required this.onStatus, required this.pendingIds});
  final List<LifeRecord> records;
  final VoidCallback onAdd;
  final ValueChanged<LifeRecord> onOpen;
  final void Function(LifeRecord, WishStatus) onStatus;
  final Set<String> pendingIds;

  @override
  State<WishesPage> createState() => _WishesPageState();
}

class _WishesPageState extends State<WishesPage> {
  WishStatus? _status;
  String? _category;
  String _query = '';

  Future<void> _chooseStatus(LifeRecord wish) async {
    final status = await showDialog<WishStatus>(context: context,
      builder: (context) => SimpleDialog(title: const Text('愿望状态'), children: [
        for (final status in WishStatus.values)
          SimpleDialogOption(onPressed: () => Navigator.pop(context, status),
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(status.label))),
      ]));
    if (status != null && mounted) widget.onStatus(wish, status);
  }

  @override
  Widget build(BuildContext context) {
    final wishes = widget.records.where((r) => r.kind == RecordKind.wish && !r.isPrivate).toList();
    final query = _query.trim().toLowerCase();
    final results = wishes.where((r) =>
      (_status == null || r.wishStatus == _status) &&
      (_category == null || (r.details['category'] ?? '生活') == _category) &&
      '${r.title} ${r.note}'.toLowerCase().contains(query)).toList()
      ..sort((a, b) {
        final status = a.wishStatus.index.compareTo(b.wishStatus.index);
        return status == 0 ? b.updatedAt.compareTo(a.updatedAt) : status;
      });
    final theme = Theme.of(context);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
      Card(color: theme.colorScheme.tertiaryContainer,
        child: Padding(padding: const EdgeInsets.all(20), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('想做的事，慢慢实现。', style: theme.textTheme.headlineSmall?.copyWith(
              color: theme.colorScheme.onTertiaryContainer)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final status in WishStatus.values)
                Chip(label: Text('${status.label} ${wishes.where((r) => r.wishStatus == status).length}')),
            ]),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(onPressed: widget.onAdd,
              icon: const Icon(Icons.add), label: const Text('写下愿望')),
          ],
        )),
      ),
      const SizedBox(height: 16),
      TextField(onChanged: (value) => setState(() => _query = value),
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: '搜索愿望')),
      const SizedBox(height: 12),
      Wrap(spacing: 8, children: [
        ChoiceChip(label: const Text('全部状态'), selected: _status == null,
          onSelected: (_) => setState(() => _status = null)),
        for (final status in WishStatus.values)
          ChoiceChip(key: ValueKey('wish-filter-${status.name}'), label: Text(status.label),
            selected: _status == status,
            onSelected: (_) => setState(() => _status = status)),
      ]),
      Wrap(spacing: 8, children: [
        ChoiceChip(label: const Text('全部分类'), selected: _category == null,
          onSelected: (_) => setState(() => _category = null)),
        for (final category in ['生活', '旅行', '成长', '其他'])
          ChoiceChip(label: Text(category), selected: _category == category,
            onSelected: (_) => setState(() => _category = category)),
      ]),
      SectionTitle('愿望清单（${results.length}）'),
      if (results.isEmpty) EmptyCard(
        message: wishes.isEmpty ? '不必急着实现，先记下心里的期待。' : '没有符合筛选条件的愿望。',
        action: wishes.isEmpty ? '写下第一个愿望' : null,
        onPressed: wishes.isEmpty ? widget.onAdd : null),
      for (final wish in results) Card(child: ListTile(
        key: ValueKey('wish-${wish.id}'),
        leading: Icon(switch (wish.wishStatus) {
          WishStatus.wishlist => Icons.star_outline,
          WishStatus.active => Icons.explore_outlined,
          WishStatus.fulfilled => Icons.check_circle_outline,
        }, color: theme.colorScheme.tertiary),
        title: Text(wish.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text('${wish.wishStatus.label} · ${wish.details['category'] ?? '生活'} · ${wish.localDate}'),
        onTap: widget.pendingIds.contains(wish.id) ? null : () => widget.onOpen(wish),
        trailing: widget.pendingIds.contains(wish.id)
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
          : IconButton(
              key: ValueKey('wish-status-${wish.id}'), tooltip: '更改愿望状态',
              icon: const Icon(Icons.more_horiz),
              onPressed: () => _chooseStatus(wish),
            ),
      )),
    ]);
  }
}
