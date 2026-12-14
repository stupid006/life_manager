import 'package:flutter/material.dart';

import '../core/date_utils.dart';

enum RecordKind {
  diary('日记', Icons.edit_note),
  finance('收支', Icons.account_balance_wallet_outlined),
  workout('训练', Icons.fitness_center),
  task('计划', Icons.checklist),
  wish('愿望', Icons.star_outline);

  const RecordKind(this.label, this.icon);
  final String label;
  final IconData icon;
}

class LifeRecord {
  const LifeRecord({
    required this.id,
    required this.kind,
    required this.localDate,
    required this.occurredAt,
    required this.timezone,
    required this.title,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    this.privacy = 'local',
  });

  final String id;
  final RecordKind kind;
  final String localDate;
  final String occurredAt;
  final String timezone;
  final String title;
  final String note;
  final String createdAt;
  final String updatedAt;
  final String privacy;

  bool get isFinancial => kind == RecordKind.finance;
  bool get isPrivate => privacy == 'private';

  Map<String, Object?> toMap() => {
    'id': id,
    'kind': kind.name,
    'local_date': localDate,
    'occurred_at': occurredAt,
    'timezone': timezone,
    'title': title,
    'note': note,
    'privacy': privacy,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };

  factory LifeRecord.fromMap(Map<String, Object?> map) => LifeRecord(
    id: map['id'] as String,
    kind: RecordKind.values.byName(map['kind'] as String),
    localDate: map['local_date'] as String,
    occurredAt: map['occurred_at'] as String,
    timezone: map['timezone'] as String,
    title: map['title'] as String,
    note: map['note'] as String,
    privacy: map['privacy'] as String,
    createdAt: map['created_at'] as String,
    updatedAt: map['updated_at'] as String,
  );

  LifeRecord edit({
    required RecordKind kind,
    required DateTime date,
    required String title,
    required String note,
    required bool private,
  }) {
    final changedDate = dateKey(date) != localDate;
    final previousOffset = Duration(minutes: int.parse(timezone));
    final originalLocal = DateTime.parse(occurredAt).add(previousOffset);
    final occurred = DateTime(date.year, date.month, date.day,
        originalLocal.hour, originalLocal.minute, originalLocal.second);
    return LifeRecord(
      id: id,
      kind: kind,
      localDate: changedDate ? dateKey(date) : localDate,
      occurredAt: changedDate ? occurred.toUtc().toIso8601String() : occurredAt,
      timezone: changedDate ? occurred.timeZoneOffset.inMinutes.toString() : timezone,
      title: title.trim(),
      note: note.trim(),
      privacy: private ? 'private' : 'local',
      createdAt: createdAt,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
  }

  factory LifeRecord.create({
    required String id,
    required RecordKind kind,
    required DateTime date,
    required String title,
    required String note,
    required bool private,
  }) {
    final now = DateTime.now();
    final occurred = DateTime(date.year, date.month, date.day,
        now.hour, now.minute, now.second);
    final stamp = now.toUtc().toIso8601String();
    return LifeRecord(
      id: id,
      kind: kind,
      localDate: dateKey(occurred),
      occurredAt: occurred.toUtc().toIso8601String(),
      timezone: occurred.timeZoneOffset.inMinutes.toString(),
      title: title.trim(),
      note: note.trim(),
      privacy: private ? 'private' : 'local',
      createdAt: stamp,
      updatedAt: stamp,
    );
  }
}
