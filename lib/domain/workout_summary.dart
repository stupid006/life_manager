import 'life_record.dart';

/// Counts complete entries only; never infer missing weights, sets or reps.
class WorkoutSummary {
  WorkoutSummary(Iterable<LifeRecord> source) : records = source.where((record) =>
    record.kind == RecordKind.workout && !record.isPrivate).toList();

  final List<LifeRecord> records;
  int get days => records.map((record) => record.localDate).toSet().length;
  List<LifeRecord> get measured => records.where(hasMetrics).toList();
  int get sets => measured.fold(0, (sum, record) => sum + (record.details['sets'] as int));
  int get volumeGrams => measured.fold(0, (sum, record) => sum +
    (record.details['weight_grams'] as int) *
    (record.details['sets'] as int) * (record.details['reps'] as int));

  static bool hasMetrics(LifeRecord record) {
    final d = record.details;
    return d['weight_grams'] is int && (d['weight_grams'] as int) >= 0 &&
        d['sets'] is int && (d['sets'] as int) > 0 &&
        d['reps'] is int && (d['reps'] as int) > 0;
  }

  static String exerciseKey(LifeRecord record) =>
      record.title.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  Map<String, WorkoutSummary> get exercises {
    final groups = <String, List<LifeRecord>>{};
    for (final record in records) {
      groups.putIfAbsent(exerciseKey(record), () => []).add(record);
    }
    final sorted = groups.entries.toList()..sort((a, b) {
      final count = b.value.length.compareTo(a.value.length);
      return count == 0 ? a.key.compareTo(b.key) : count;
    });
    return {for (final group in sorted)
      group.value.first.title.trim(): WorkoutSummary(group.value)};
  }

  static String kilograms(int grams) {
    if (grams % 1000 == 0) return '${grams ~/ 1000}';
    return (grams / 1000).toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
  }
}
