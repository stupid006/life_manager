import 'dart:convert';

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

enum WishStatus {
  wishlist('想做'), active('进行中'), fulfilled('已实现');

  const WishStatus(this.label);
  final String label;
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
    this.details = const {},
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
  final Map<String, Object?> details;

  List<String> get detailLabels => switch (kind) {
    RecordKind.diary => [if (details['mood'] != null) '心情：${details['mood']}'],
    RecordKind.workout => [
      if (details['weight_grams'] is int) '${(details['weight_grams'] as int) / 1000} kg',
      if (details['sets'] != null) '${details['sets']} 组',
      if (details['reps'] != null) '每组 ${details['reps']} 次',
    ],
    RecordKind.task => [
      isTaskCompleted ? '已完成' : '待办',
      if (details['priority'] != null) '优先级：${details['priority']}',
    ],
    RecordKind.wish => [wishStatus.label,
      if (details['category'] != null) '分类：${details['category']}'],
    RecordKind.finance => [],
  };

  bool get isFinancial => kind == RecordKind.finance;
  bool get isPrivate => privacy == 'private';
  WishStatus get wishStatus => WishStatus.values.firstWhere(
    (status) => status.name == details['wish_status'],
    orElse: () => WishStatus.wishlist,
  );

  LifeRecord setWishStatus(WishStatus status, {DateTime? at}) {
    if (kind != RecordKind.wish) throw StateError('Only wishes have wish status');
    if (wishStatus == status) return this;
    final stamp = (at ?? DateTime.now()).toUtc().toIso8601String();
    final updatedDetails = {...details, 'wish_status': status.name};
    if (status == WishStatus.fulfilled) {
      updatedDetails['fulfilled_at'] = stamp;
    } else {
      updatedDetails.remove('fulfilled_at');
    }
    return LifeRecord.fromMap({...toMap(),
      'updated_at': stamp, 'details': jsonEncode(updatedDetails),
    });
  }
  bool get isTaskCompleted => kind == RecordKind.task &&
      details['completed_at'] is String &&
      DateTime.tryParse(details['completed_at'] as String) != null;

  LifeRecord setTaskCompleted(bool completed, {DateTime? at}) {
    if (kind != RecordKind.task) throw StateError('Only tasks can be completed');
    if (completed == isTaskCompleted) return this;
    final stamp = (at ?? DateTime.now()).toUtc().toIso8601String();
    final updatedDetails = Map<String, Object?>.of(details);
    if (completed) {
      updatedDetails['completed_at'] = stamp;
    } else {
      updatedDetails.remove('completed_at');
    }
    return LifeRecord.fromMap({...toMap(),
      'updated_at': stamp, 'details': jsonEncode(updatedDetails),
    });
  }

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
    'details': jsonEncode(details),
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
    details: Map<String, Object?>.from(jsonDecode(map['details'] as String? ?? '{}') as Map),
  );

  LifeRecord edit({
    required RecordKind kind,
    required DateTime date,
    required String title,
    required String note,
    required bool private,
    Map<String, Object?>? details,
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
      details: Map.unmodifiable({
        ...(details ?? (kind == this.kind ? this.details : const <String, Object?>{})),
        if (kind == RecordKind.task && this.kind == RecordKind.task && isTaskCompleted)
          'completed_at': this.details['completed_at'],
        if (kind == RecordKind.task && this.kind == RecordKind.task && this.details['next_id'] != null)
          'next_id': this.details['next_id'],
        if (kind == RecordKind.wish && this.kind == RecordKind.wish) ...{
          'wish_status': wishStatus.name,
          if (this.details['fulfilled_at'] != null)
            'fulfilled_at': this.details['fulfilled_at'],
        },
      }),
    );
  }

  factory LifeRecord.create({
    required String id,
    required RecordKind kind,
    required DateTime date,
    required String title,
    required String note,
    required bool private,
    Map<String, Object?>? details,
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
      details: Map.unmodifiable(details ?? const <String, Object?>{}),
    );
  }
}
