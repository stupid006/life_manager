import 'dart:convert';
import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import 'life_record.dart';

enum TaskRepeat {
  none('不重复'), daily('每天'), weekly('每周'), monthly('每月');
  const TaskRepeat(this.label);
  final String label;
}

extension TaskSchedule on LifeRecord {
  TaskRepeat get repeat => TaskRepeat.values.firstWhere(
    (value) => value.name == details['repeat'], orElse: () => TaskRepeat.none);
  int? get reminderMinute => kind == RecordKind.task &&
      details['reminder_minute'] is int &&
      (details['reminder_minute'] as int) >= 0 &&
      (details['reminder_minute'] as int) < 1440
      ? details['reminder_minute'] as int : null;
  String get reminderLabel {
    final minute = reminderMinute;
    return minute == null ? '不提醒' :
      '提醒 ${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
  }

  /// A completed occurrence creates at most one successor. Reopening historical
  /// occurrences never removes or duplicates a successor the user may have edited.
  ({LifeRecord completed, LifeRecord? next}) completeOccurrence({DateTime? at}) {
    if (kind != RecordKind.task) throw StateError('Only tasks repeat');
    final now = at ?? DateTime.now();
    final completed = setTaskCompleted(true, at: now);
    if (isTaskCompleted || repeat == TaskRepeat.none || details['next_id'] != null) {
      return (completed: completed, next: null);
    }
    final date = DateTime.parse(localDate);
    final today = DateTime(now.year, now.month, now.day);
    final anchor = details['repeat_day'] as int? ?? date.day;
    var nextDate = date;
    do {
      nextDate = switch (repeat) {
        TaskRepeat.daily => DateTime(nextDate.year, nextDate.month, nextDate.day + 1),
        TaskRepeat.weekly => DateTime(nextDate.year, nextDate.month, nextDate.day + 7),
        TaskRepeat.monthly => DateTime(nextDate.year, nextDate.month + 1,
          math.min(anchor, DateTime(nextDate.year, nextDate.month + 2, 0).day)),
        TaskRepeat.none => throw StateError('No repeat'),
      };
    } while (!nextDate.isAfter(today));
    // The app's supported date range ends in 2100; retain completion, no overflow.
    if (nextDate.year > 2100) return (completed: completed, next: null);
    final nextId = const Uuid().v5('7c473bb8-a966-4b17-9576-6c8c55ea07e5', 'life-manager/next/$id');
    final nextDetails = {...details}..remove('completed_at')..remove('next_id');
    nextDetails['repeat_day'] = anchor;
    final next = LifeRecord.create(id: nextId, kind: RecordKind.task,
      date: nextDate, title: title, note: note, private: isPrivate,
      details: nextDetails);
    return (completed: LifeRecord.fromMap({...completed.toMap(),
      'details': jsonEncode({...completed.details, 'next_id': nextId})}), next: next);
  }
}

/// Only scheduling identifiers/time are sent to Android. No user text or privacy
/// labels are copied into notification preferences, broadcasts or lock screens.
List<Map<String, Object>> reminderEntries(List<LifeRecord> records) => [
  for (final r in records)
    if (r.kind == RecordKind.task && !r.isTaskCompleted && r.reminderMinute != null)
      {'id': r.id, 'date': r.localDate, 'minute': r.reminderMinute!},
];

String taskScheduleLabel(LifeRecord record) =>
    '${record.repeat.label} · ${record.reminderLabel}';
