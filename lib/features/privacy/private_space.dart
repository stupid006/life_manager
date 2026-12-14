import 'package:flutter/material.dart';
import '../../domain/life_record.dart';
import '../../shared/section_widgets.dart';

class PrivateSpace extends StatefulWidget {
  const PrivateSpace({super.key, required this.records, required this.onOpen});
  final List<LifeRecord> records;
  final ValueChanged<LifeRecord> onOpen;

  @override
  State<PrivateSpace> createState() => _PrivateSpaceState();
}

class _PrivateSpaceState extends State<PrivateSpace> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final records = widget.records.where((record) =>
      record.isPrivate && !record.isFinancial &&
      '${record.title} ${record.note}'.toLowerCase().contains(query)
    ).toList();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Card(child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('已通过设备身份验证。离开页面或切换后台会自动锁定。当前仅保护应用界面，数据库尚未加密。'),
        )),
        const SizedBox(height: 12),
        TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search), labelText: '搜索私密记录',
          ),
        ),
        SectionTitle('私密记录（${records.length}）'),
        if (records.isEmpty)
          const EmptyCard(message: '没有符合条件的私密记录。创建或编辑记录时开启私密标记即可。'),
        for (final record in records)
          Card(child: ListTile(
            leading: Icon(record.kind.icon),
            title: Text(record.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('${record.localDate} · ${record.kind.label}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => widget.onOpen(record),
          )),
      ],
    );
  }
}
