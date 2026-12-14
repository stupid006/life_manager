String dateKey(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

String chineseDate(DateTime date) =>
    '${date.year}年${date.month}月${date.day}日';

bool sameDay(DateTime a, DateTime b) => dateKey(a) == dateKey(b);
