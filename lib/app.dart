import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_theme.dart';
import 'data/record_store.dart';
import 'domain/life_record.dart';
import 'features/calendar/calendar_page.dart';
import 'features/home/home_page.dart';
import 'features/profile/profile_page.dart';
import 'features/record/record_sheet.dart';
import 'features/record/record_detail.dart';
import 'features/review/review_page.dart';

class LifeManagerApp extends StatefulWidget {
  const LifeManagerApp({super.key, required this.store});
  final RecordStore store;

  @override
  State<LifeManagerApp> createState() => _LifeManagerAppState();
}

class _LifeManagerAppState extends State<LifeManagerApp> {
  ThemeMode _theme = ThemeMode.system;
  List<LifeRecord> _records = [];
  bool _loading = true;
  bool _failed = false;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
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
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _failed = true; });
    }
  }

  Future<void> _save(LifeRecord record) async {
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

  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Life Manager',
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: _messenger,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: lifeTheme(Brightness.light),
    darkTheme: lifeTheme(Brightness.dark),
    themeMode: _theme,
    home: Builder(builder: (context) {
      void openRecord({RecordKind? kind, DateTime? date}) {
        showRecordSheet(context, initialKind: kind, initialDate: date, onSave: _save);
      }

      Future<void> openDetail(LifeRecord record) async {
        final action = await showRecordDetail(context, record);
        if (!context.mounted || action == null) return;
        if (action == RecordAction.edit) {
          await showRecordSheet(context, existing: record, onSave: _save);
        } else {
          final confirmed = await confirmDelete(context);
          if (!confirmed || !mounted) return;
          try {
            await widget.store.deleteRecord(record.id);
            if (mounted) {
              setState(() => _records = _records.where((item) => item.id != record.id).toList());
              _messenger.currentState?.showSnackBar(const SnackBar(content: Text('记录已删除')));
            }
          } catch (_) {
            _messenger.currentState?.showSnackBar(const SnackBar(content: Text('删除失败，记录未移除')));
          }
        }
      }

      void openFinance() {
        showDialog<void>(context: context, builder: (context) => AlertDialog(
          title: const Text('财务管理'),
          content: const Text('账户、流水与分析将在后续版本开放。本版本不录入真实金额。'),
          actions: [TextButton(onPressed: () => Navigator.pop(context),
              child: const Text('关闭'))],
        ));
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
                    onOpen: openDetail),
                  CalendarPage(records: _records,
                    onAdd: (date) => openRecord(date: date), onOpen: openDetail),
                  const SizedBox.shrink(),
                  ReviewPage(records: _records, onOpen: openDetail),
                  ProfilePage(themeMode: _theme, onThemeChanged: _setTheme,
                    onFinance: openFinance),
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
