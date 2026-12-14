import 'life_record.dart';

/// Ordinary task surfaces never include private records, even in their counts.
List<LifeRecord> publicTasks(Iterable<LifeRecord> records) => records
    .where((record) => record.kind == RecordKind.task && !record.isPrivate)
    .toList()
  ..sort((a, b) {
    final date = a.localDate.compareTo(b.localDate);
    if (date != 0) return date;
    final priority = (b.details['priority'] == '重要' ? 1 : 0)
        .compareTo(a.details['priority'] == '重要' ? 1 : 0);
    return priority != 0 ? priority : a.createdAt.compareTo(b.createdAt);
  });
