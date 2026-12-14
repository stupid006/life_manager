import 'package:flutter/material.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.themeMode,
    required this.onThemeChanged, required this.onFinance});
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final VoidCallback onFinance;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
    children: [
      Text('我的生活空间', style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 16),
      Card(child: ListTile(
        leading: const Icon(Icons.palette_outlined),
        title: const Text('外观'),
        subtitle: const Text('选择适合自己的主题'),
        trailing: DropdownButton<ThemeMode>(
          value: themeMode,
          onChanged: (value) { if (value != null) onThemeChanged(value); },
          items: const [
            DropdownMenuItem(value: ThemeMode.system, child: Text('跟随系统')),
            DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
            DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
          ],
        ),
      )),
      Card(child: ListTile(
        leading: const Icon(Icons.account_balance_wallet_outlined),
        title: const Text('财务管理'),
        subtitle: const Text('独立模块 · 尚未开放'),
        trailing: const Icon(Icons.chevron_right),
        onTap: onFinance,
      )),
      const Card(child: ListTile(
        leading: Icon(Icons.lock_outline),
        title: Text('本地数据'),
        subtitle: Text('本版本使用设备本地数据库，不连接云端。卸载会丢失记录，暂无备份功能。'),
      )),
      const Card(child: ListTile(
        leading: Icon(Icons.auto_awesome_outlined),
        title: Text('AI 助手'),
        subtitle: Text('默认关闭 · 尚未接入'),
      )),
      const Card(child: ListTile(
        leading: Icon(Icons.info_outline),
        title: Text('Life Manager'),
        subtitle: Text('V0.0.1 · 测试版'),
      )),
    ],
  );
}
