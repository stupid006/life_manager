import 'package:flutter/material.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.themeMode,
    required this.onThemeChanged, required this.onFinance,
    required this.onPrivate, required this.authenticating, required this.onBackup,
    required this.notificationsEnabled, required this.reminderFailed,
    required this.onNotificationSettings, required this.onReminderRetry});
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final VoidCallback onFinance;
  final VoidCallback onPrivate;
  final bool authenticating;
  final VoidCallback onBackup;
  final bool notificationsEnabled;
  final bool reminderFailed;
  final VoidCallback onNotificationSettings;
  final VoidCallback onReminderRetry;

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
        subtitle: const Text('账户 · 收支转账 · 余额快照'),
        trailing: const Icon(Icons.chevron_right),
        onTap: onFinance,
      )),
      Card(child: ListTile(
        leading: const Icon(Icons.lock_outline),
        title: const Text('私密空间'),
        subtitle: const Text('使用手机身份验证查看私密记录'),
        trailing: authenticating ? const SizedBox(width: 24, height: 24,
            child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.chevron_right),
        onTap: authenticating ? null : onPrivate,
      )),
      Card(child: ListTile(
        leading: const Icon(Icons.save_alt),
        title: const Text('备份与恢复'),
        subtitle: const Text('导出到自己的文件 · 合并恢复不覆盖已有记录'),
        trailing: const Icon(Icons.chevron_right),
        onTap: onBackup,
      )),
      Card(child: ListTile(
        leading: const Icon(Icons.notifications_outlined), title: const Text('计划提醒'),
        subtitle: Text(reminderFailed ? '提醒同步失败，点此重试' : notificationsEnabled
          ? '通知已允许 · 每条计划单独设置，默认不提醒' : '系统通知未开启 · 点此设置'),
        trailing: const Icon(Icons.chevron_right),
        onTap: reminderFailed ? onReminderRetry : onNotificationSettings,
      )),
      const Card(child: ListTile(
        leading: Icon(Icons.auto_awesome_outlined),
        title: Text('AI 助手'),
        subtitle: Text('默认关闭 · 尚未接入'),
      )),
      const Card(child: ListTile(
        leading: Icon(Icons.info_outline),
        title: Text('Life Manager'),
        subtitle: Text('V0.0.7 · 固定签名新版 · 旧记录请从备份导入'),
      )),
    ],
  );
}
