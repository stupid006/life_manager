import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_theme.dart';
import 'data/record_store.dart';
import 'data/finance_store.dart';
import 'features/finance/finance_page.dart';
import 'domain/life_record.dart';
import 'domain/task_schedule.dart';
import 'features/reminders/reminder_service.dart';
import 'features/calendar/calendar_page.dart';
import 'features/home/home_page.dart';
import 'features/profile/profile_page.dart';
import 'features/record/record_sheet.dart';
import 'features/record/record_detail.dart';
import 'features/review/review_page.dart';
import 'features/privacy/device_auth.dart';
import 'features/privacy/private_space.dart';
import 'features/tasks/tasks_page.dart';
import 'features/backup/backup_files.dart';
import 'features/backup/backup_page.dart';
import 'features/wishes/wishes_page.dart';
import 'features/workouts/workouts_page.dart';

class LifeManagerApp extends StatefulWidget {
  const LifeManagerApp({super.key, required this.store, this.deviceAuth, this.reminders});
  final RecordStore store;
  final DeviceAuth? deviceAuth;
  final ReminderService? reminders;

  @override
  State<LifeManagerApp> createState() => _LifeManagerAppState();
}

class _LifeManagerAppState extends State<LifeManagerApp> with WidgetsBindingObserver {
  ThemeMode _theme = ThemeMode.system;
  List<LifeRecord> _records = [];
  bool _loading = true;
  bool _failed = false;
  int _tab = 0;
  bool _tasksOpen = false;
  RecordKind? _module;
  final _pendingStatusIds = <String>{};
  bool _privateUnlocked = false;
  bool _authenticating = false;
  int _privateEpoch = 0;
  late final DeviceAuth _deviceAuth = widget.deviceAuth ?? AndroidDeviceAuth();
  final _navigator = GlobalKey<NavigatorState>();
  late final ReminderService _reminders = widget.reminders ?? AndroidReminderService();
  Future<void> _reminderQueue = Future.value();
  bool _notificationsEnabled = false;
  bool _reminderFailed = false;

  Future<void> _syncReminders() {
    // Serialize snapshots so a slow older sync cannot reinstate a deleted alarm.
    _reminderQueue = _reminderQueue.then((_) async {
      if (!mounted || _loading || _failed) return;
      try {
        final enabled = await _reminders.sync(List.of(_records));
        if (mounted) {
          setState(() {
            _notificationsEnabled = enabled;
            _reminderFailed = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _reminderFailed = true);
      }
    });
    return _reminderQueue;
  }

  Future<void> _notificationSettings() async {
    try { await _reminders.openSettings(); }
    catch (_) {
      _messenger.currentState?.showSnackBar(const SnackBar(content: Text('无法打开通知设置，请在手机设置中检查。')));
    }
  }


  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncReminders();
    if (state != AppLifecycleState.resumed && _privateUnlocked) {
      _lockPrivate();
    }
  }

  void _lockPrivate() {
    if (!_privateUnlocked) return;
    _privateEpoch++;
    setState(() => _privateUnlocked = false);
    _navigator.currentState?.popUntil((route) => route.isFirst);
  }

  Future<void> _openPrivate() async {
    if (_authenticating || _privateUnlocked) return;
    setState(() => _authenticating = true);
    bool authenticated = false;
    try {
      authenticated = await _deviceAuth.authenticate();
    } catch (_) {
      // Authentication errors must never grant access.
    }
    if (!mounted) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final allowed = authenticated &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
    setState(() {
      _authenticating = false;
      _privateUnlocked = allowed;
      if (allowed) _privateEpoch++;
    });
    if (!allowed) {
      _messenger.currentState?.showSnackBar(const SnackBar(
        content: Text('未通过身份验证。请先设置手机锁屏密码或指纹，再试一次。'),
      ));
    }
  }

  Future<void> _load() async {
    setState(() { _loading = true; _failed = false; });
    try {
      final records = await widget.store.listRecords();
      final storedTheme = await widget.store.readSetting('theme');
      if (!mounted) return;
      setState(() {
        _records = records;
        _theme = ThemeMode.values.firstWhere(
          (mode) => mode.name == storedTheme,
          orElse: () => ThemeMode.system,
        );
        _loading = false;
      });
      await _syncReminders();
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _failed = true; });
    }
  }

  Future<void> _save(LifeRecord record) async {
    final previous = _records.where((item) => item.id == record.id).firstOrNull;
    if (_records.any((item) => item.id == record.id)) {
      await widget.store.updateRecord(record);
    } else {
      await widget.store.saveRecord(record);
    }
    if (!mounted) return;
    setState(() {
      _records = [..._records.where((item) => item.id != record.id), record]..sort((a, b) {
        final date = b.localDate.compareTo(a.localDate);
        return date == 0 ? b.createdAt.compareTo(a.createdAt) : date;
      });
    });
    if (record.reminderMinute != null && !record.isTaskCompleted &&
        (previous?.reminderMinute == null)) {
      try { await _reminders.requestPermission(); } catch (_) { /* Sync exposes failure. */ }
    }
    await _syncReminders();
    if (record.reminderMinute != null && !record.isTaskCompleted &&
        (!_notificationsEnabled || _reminderFailed)) {
      _messenger.currentState?.showSnackBar(SnackBar(content: Text(_reminderFailed
        ? '计划已保存，提醒同步失败，请到我的页面重试。'
        : '计划已保存，系统通知未开启；可在我的页面打开通知设置。')));
    }
  }

  Future<void> _setTheme(ThemeMode mode) async {
    try {
      await widget.store.writeSetting('theme', mode.name);
      if (mounted) setState(() => _theme = mode);
    } catch (_) {
      _messenger.currentState?.showSnackBar(
        const SnackBar(content: Text('主题保存失败，请重试')),
      );
    }
  }

  Future<void> _toggleTask(LifeRecord record) async {
    if (_pendingStatusIds.contains(record.id) ||
        (record.isPrivate && !_privateUnlocked)) {
      return;
    }
    final current = _records.where((item) => item.id == record.id).firstOrNull;
    if (current == null || current.kind != RecordKind.task) return;
    setState(() => _pendingStatusIds.add(record.id));
    try {
      final change = current.isTaskCompleted ? null : current.completeOccurrence();
      if (change?.next != null) {
        await widget.store.completeTask(change!.completed, change.next!);
        if (!mounted) return;
        setState(() => _records = [..._records.where((r) => r.id != current.id),
          change.completed, change.next!]);
        await _syncReminders();
      } else {
        await _save(current.setTaskCompleted(!current.isTaskCompleted));
      }
      _messenger.currentState?.showSnackBar(SnackBar(content:
        Text(current.isTaskCompleted ? (current.details['next_id'] != null
            ? '已恢复本次待办，不影响已生成的下一次' : '已恢复为待办') :
          change?.next != null ? '本次已完成，已生成下一次计划' : '计划已完成')));
    } catch (_) {
      _messenger.currentState?.showSnackBar(const SnackBar(
        content: Text('状态保存失败，计划保持原状，请重试。')));
    } finally {
      if (mounted) setState(() => _pendingStatusIds.remove(record.id));
    }
  }

  final _messenger = GlobalKey<ScaffoldMessengerState>();

  Future<void> _changeWishStatus(LifeRecord record, WishStatus status) async {
    if (_pendingStatusIds.contains(record.id)) return;
    final current = _records.where((item) => item.id == record.id).firstOrNull;
    if (current == null || current.kind != RecordKind.wish ||
        (current.isPrivate && !_privateUnlocked) || current.wishStatus == status) {
      return;
    }
    setState(() => _pendingStatusIds.add(record.id));
    try {
      await _save(current.setWishStatus(status));
      _messenger.currentState?.showSnackBar(SnackBar(content: Text('愿望已设为${status.label}')));
    } catch (_) {
      _messenger.currentState?.showSnackBar(const SnackBar(
        content: Text('状态保存失败，愿望保持原状，请重试。')));
    } finally {
      if (mounted) setState(() => _pendingStatusIds.remove(record.id));
    }
  }

  void _openFinance(BuildContext context) {
    final store = widget.store;
    if (store is! FinanceStore) {
      _messenger.currentState?.showSnackBar(const SnackBar(content: Text('当前存储不支持账本。')));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => FinancePage(store: store as FinanceStore)));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Life Manager',
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: _messenger,
    navigatorKey: _navigator,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: lifeTheme(Brightness.light),
    darkTheme: lifeTheme(Brightness.dark),
    themeMode: _theme,
    home: Builder(builder: (context) {
      void openRecord({RecordKind? kind, DateTime? date}) {
        showRecordEditor(context, initialKind: kind, initialDate: date, onSave: _save,
          onFinance: () => _openFinance(context));
      }

      Future<void> openDetail(LifeRecord record) async {
        if (_pendingStatusIds.contains(record.id)) return;
        if (record.isPrivate && !_privateUnlocked) {
          await _openPrivate();
          return;
        }
        final epoch = _privateEpoch;
        bool authorized() => !record.isPrivate ||
            (_privateUnlocked && _privateEpoch == epoch);
        final action = await showRecordDetail(context, record,
            allowPrivate: _privateUnlocked);
        if (!context.mounted || action == null || !authorized()) return;
        if (action == RecordAction.edit) {
          await showRecordEditor(context, existing: record, onFinance: () => _openFinance(context), onSave: (edited) async {
            if (!authorized()) throw StateError('Private session locked');
            await _save(edited);
          });
        } else if (action == RecordAction.toggleCompletion) {
          await _toggleTask(record);
        } else if (action == RecordAction.changeWishStatus) {
          final status = await showDialog<WishStatus>(context: context,
            builder: (context) => SimpleDialog(title: const Text('愿望状态'), children: [
              for (final status in WishStatus.values)
                SimpleDialogOption(onPressed: () => Navigator.pop(context, status),
                  child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(status.label))),
            ]));
          if (status != null && mounted && authorized()) {
            await _changeWishStatus(record, status);
          }
        } else if (action == RecordAction.delete) {
          final confirmed = await confirmDelete(context);
          if (!confirmed || !mounted || !authorized()) return;
          try {
            await widget.store.deleteRecord(record.id);
            if (mounted) {
              setState(() => _records = _records.where((item) => item.id != record.id).toList());
              await _syncReminders();
              _messenger.currentState?.showSnackBar(const SnackBar(content: Text('记录已删除')));
            }
          } catch (_) {
            _messenger.currentState?.showSnackBar(const SnackBar(content: Text('删除失败，记录未移除')));
          }
        }
      }

      void openFinance() => _openFinance(context);

      if (_privateUnlocked) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _lockPrivate();
          },
          child: Scaffold(
            appBar: AppBar(
              title: const Text('私密空间'),
              leading: IconButton(tooltip: '锁定私密空间',
                  onPressed: _lockPrivate, icon: const Icon(Icons.lock_outline)),
            ),
            body: SafeArea(child: PrivateSpace(records: _records, onOpen: openDetail)),
          ),
        );
      }
      if (_tasksOpen) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) setState(() => _tasksOpen = false);
          },
          child: Scaffold(
            appBar: AppBar(title: const Text('我的计划'),
              leading: IconButton(tooltip: '返回首页',
                onPressed: () => setState(() => _tasksOpen = false),
                icon: const Icon(Icons.arrow_back))),
            body: SafeArea(child: Column(children: [
              if ((_reminderFailed || !_notificationsEnabled) && _records.any((r) =>
                  !r.isPrivate && !r.isTaskCompleted && r.reminderMinute != null))
                ListTile(leading: const Icon(Icons.notifications_off_outlined),
                  title: Text(_reminderFailed ? '提醒同步失败' : '系统通知未开启'),
                  subtitle: const Text('不影响记录计划；开启提醒后需允许通知。'),
                  trailing: TextButton(onPressed: _reminderFailed ? _syncReminders : _notificationSettings,
                    child: Text(_reminderFailed ? '重试' : '设置'))),
              Expanded(child: TasksPage(records: _records,
              onOpen: openDetail, onToggle: _toggleTask,
              pendingIds: _pendingStatusIds,
              onAdd: () => openRecord(kind: RecordKind.task))),
            ])),
          ),
        );
      }
      if (_module != null) {
        final wishModule = _module == RecordKind.wish;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) setState(() => _module = null);
          },
          child: Scaffold(
            appBar: AppBar(title: Text(wishModule ? '我的愿望' : '训练回顾'),
              leading: IconButton(tooltip: '返回首页',
                onPressed: () => setState(() => _module = null), icon: const Icon(Icons.arrow_back))),
            body: SafeArea(child: wishModule
              ? WishesPage(records: _records, onOpen: openDetail,
                  onAdd: () => openRecord(kind: RecordKind.wish),
                  onStatus: _changeWishStatus, pendingIds: _pendingStatusIds)
              : WorkoutsPage(records: _records, onOpen: openDetail,
                  onAdd: () => openRecord(kind: RecordKind.workout))),
          ),
        );
      }
      final titles = ['首页', '日历', '记录', '回顾', '我的'];
      return Scaffold(
        appBar: AppBar(title: Text(_tab == 0 ? 'Life Manager' : titles[_tab])),
        body: SafeArea(
          child: _loading ? const Center(child: CircularProgressIndicator())
              : _failed ? Center(child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('无法打开本地数据库'),
                  TextButton(onPressed: _load, child: const Text('重试')),
                ],
              ))
              : IndexedStack(
                index: _tab,
                children: [
                  HomePage(records: _records,
                    onAdd: (kind) => openRecord(kind: kind), onFinance: openFinance,
                    onOpen: openDetail,
                    onTasks: () => setState(() => _tasksOpen = true),
                    onWishes: () => setState(() => _module = RecordKind.wish),
                    onWorkouts: () => setState(() => _module = RecordKind.workout),
                    onToggleTask: _toggleTask, pendingTaskIds: _pendingStatusIds),
                  CalendarPage(records: _records,
                    onAdd: (date) => openRecord(date: date), onOpen: openDetail),
                  const SizedBox.shrink(),
                  ReviewPage(records: _records, onOpen: openDetail),
                  ProfilePage(themeMode: _theme, onThemeChanged: _setTheme,
                    notificationsEnabled: _notificationsEnabled, reminderFailed: _reminderFailed,
                    onNotificationSettings: _notificationSettings, onReminderRetry: _syncReminders,
                    onFinance: openFinance, onPrivate: _openPrivate,
                    onBackup: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => BackupPage(store: widget.store,
                        auth: _deviceAuth, files: AndroidBackupFiles(), onImported: _load))),
                    authenticating: _authenticating),
                ],
              ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) {
            if (_loading || _failed) return;
            if (index == 2) {
              openRecord();
            } else {
              setState(() => _tab = index);
            }
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home), label: '首页'),
            NavigationDestination(icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month), label: '日历'),
            NavigationDestination(icon: Icon(Icons.add_circle_outline),
                selectedIcon: Icon(Icons.add_circle), label: '记录'),
            NavigationDestination(icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights), label: '回顾'),
            NavigationDestination(icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person), label: '我的'),
          ],
        ),
      );
    }),
  );
}
