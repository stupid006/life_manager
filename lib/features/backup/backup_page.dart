import 'package:flutter/material.dart';

import '../../data/record_backup.dart';
import '../../data/record_store.dart';
import '../../data/finance_store.dart';
import '../privacy/device_auth.dart';
import 'backup_files.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key, required this.store, required this.auth,
    required this.files, required this.onImported});
  final RecordStore store;
  final DeviceAuth auth;
  final BackupFiles files;
  final Future<void> Function() onImported;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _busy = false;
  String? _status;

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: Text(title), content: Text(message), actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('继续')),
        ],
      )) ?? false;

  Future<void> _run({required bool exporting}) async {
    if (_busy) return;
    setState(() { _busy = true; _status = null; });
    try {
      if (!await widget.auth.authenticate()) {
        if (mounted) setState(() => _status = '未通过设备身份验证，操作已取消。');
        return;
      }
      if (!mounted) return;
      if (exporting) {
        if (!await _confirm('导出全部记录？',
            '备份包含私密记录及财务账本，文件未加密。请保存到你信任的位置，不要发到公开仓库或群聊。')) {
          return;
        }
        if (!mounted) return;
        final store = widget.store;
        final finance = store is FinanceStore ? await (store as FinanceStore).readFinance() : null;
        final text = RecordBackup.encode(await store.listRecords(), finance: finance);
        final saved = await widget.files.save(text);
        if (mounted) setState(() => _status = saved ? '备份文件已保存。' : '已取消导出。');
      } else {
        final text = await widget.files.pick();
        if (text == null || !mounted) return;
        final bundle = RecordBackup.decodeBundle(text);
        final records = bundle.records;
        final total = records.length + bundle.finance.count;
        if (bundle.finance.count > 0 && widget.store is! FinanceStore) {
          throw const FormatException('当前存储不支持账本恢复');
        }
        if (!await _confirm('导入 $total 条记录？',
            '只添加本机没有的记录；相同 ID 的记录及同月份预算保留本机版本。现有记录不会被删除或覆盖。账本引用或同日快照冲突会拒绝整包导入。')) {
          return;
        }
        if (!mounted) return;
        final store = widget.store;
        final added = store is FinanceStore
          ? await (store as FinanceStore).importAll(records, bundle.finance)
          : await store.importRecords(records);
        await widget.onImported();
        if (mounted) setState(() => _status = '已导入 $added 条，跳过 ${total - added} 条已有记录。');
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _status = '文件校验失败：${error.message}。');
    } catch (_) {
      if (mounted) setState(() => _status = '操作失败，请重试；现有记录不会被删除。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('备份与恢复')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
        Text('把记录留在自己手里', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text('导出日记、训练、计划、愿望及财务账本（账户、流水、余额快照、月度预算）。包含私密内容，JSON 文件未加密；附件与设置不在本次备份范围内。'),
        const SizedBox(height: 24),
        FilledButton.icon(onPressed: _busy ? null : () => _run(exporting: true),
          icon: const Icon(Icons.file_upload_outlined), label: const Text('导出备份')),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _busy ? null : () => _run(exporting: false),
          icon: const Icon(Icons.file_download_outlined), label: const Text('从文件恢复')),
        const SizedBox(height: 16),
        const Text('恢复前会校验整个文件，确认后合并导入。支持旧版备份及数据导出工具生成的 JSON。本版导出的备份需 V0.0.8 或以后版本恢复，最大 10 MB。'),
        if (_busy) const Padding(padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator())),
        if (_status != null) Padding(padding: const EdgeInsets.only(top: 20),
          child: Semantics(liveRegion: true, child: Text(_status!))),
      ])),
    ),
  );
}
