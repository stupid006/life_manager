import 'package:flutter/material.dart';

import '../../core/date_utils.dart';
import '../../domain/life_record.dart';
import '../../shared/section_widgets.dart';

class ReviewPage extends StatefulWidget {
  const ReviewPage({super.key, required this.records, required this.onOpen});
  final List<LifeRecord> records;
  final ValueChanged<LifeRecord> onOpen;

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final prefix = dateKey(_month).substring(0, 7);
    final monthly = widget.records.where((r) =>
        r.localDate.startsWith(prefix) && !r.isFinancial && !r.isPrivate).toList();
    final query = _query.trim().toLowerCase();
    final results = monthly.where((r) =>
        '${r.title} ${r.note}'.toLowerCase().contains(query)).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text('回看生活留下的痕迹',
            style: Theme.of(context).textTheme.headlineSmall),
        Row(children: [
          IconButton(tooltip: '上个月', onPressed: () => setState(() {
            _month = DateTime(_month.year, _month.month - 1);
          }), icon: const Icon(Icons.chevron_left)),
          Expanded(child: Text('${_month.year}年${_month.month}月',
              textAlign: TextAlign.center)),
          IconButton(tooltip: '下个月', onPressed: () => setState(() {
            _month = DateTime(_month.year, _month.month + 1);
          }), icon: const Icon(Icons.chevron_right)),
        ]),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${monthly.length} 条生活记录',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              for (final kind in RecordKind.values.where((k) => k != RecordKind.finance))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text('${kind.label} · ${monthly.where((r) => r.kind == kind).length}'),
                ),
              const Text('不含财务和私密记录'),
            ]),
          ),
        ),
        const SectionTitle('历史记录'),
        TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search), labelText: '搜索本月记录',
          ),
        ),
        const SizedBox(height: 12),
        if (results.isEmpty) const EmptyCard(message: '没有符合条件的记录。'),
        for (final record in results) RecordTile(record, onOpen: widget.onOpen),
      ],
    );
  }
}
