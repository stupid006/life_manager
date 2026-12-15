import 'package:flutter/services.dart';

import '../../domain/life_record.dart';
import '../../domain/task_schedule.dart';

abstract interface class ReminderService {
  Future<bool> sync(List<LifeRecord> records);
  Future<bool> requestPermission();
  Future<void> openSettings();
}

class AndroidReminderService implements ReminderService {
  static const channel = MethodChannel('life_manager/reminders');
  @override
  Future<bool> sync(List<LifeRecord> records) async =>
      await channel.invokeMethod<bool>('sync', {'entries': reminderEntries(records)}) ?? false;
  @override
  Future<bool> requestPermission() async =>
      await channel.invokeMethod<bool>('requestPermission') ?? false;
  @override
  Future<void> openSettings() => channel.invokeMethod<void>('settings');
}
