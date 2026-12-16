import 'dart:convert';

import '../domain/life_record.dart';
import '../domain/finance.dart';
import '../domain/task_schedule.dart';

class RecordBackup {
  static const maxBytes = 10 * 1024 * 1024;
  static const maxRecords = 20000;

  static String encode(List<LifeRecord> records, {FinanceData? finance}) {
    finance?.validate();
    if (records.length + (finance?.count ?? 0) > maxRecords) throw const FormatException('记录过多');
    final text = jsonEncode({
      'format': 'life_manager_backup', 'version': finance == null ? 1 : 3,
      if (finance != null) 'finance': finance.toMap(),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'records': records.map((record) => record.toMap()).toList(),
    });
    if (utf8.encode(text).length > maxBytes) throw const FormatException('备份超过 10 MB');
    return text;
  }

  static List<LifeRecord> decode(String text) {
    if (utf8.encode(text).length > maxBytes) throw const FormatException('文件超过 10 MB');
    try {
      final data = jsonDecode(text);
      if (data is! Map || data['format'] != 'life_manager_backup' ||
          data['version'] != 1 || data['records'] is! List) {
        throw const FormatException('不是受支持的 Life Manager 备份');
      }
      final rows = data['records'] as List;
      if (rows.length > maxRecords) throw const FormatException('记录过多');
      final ids = <String>{};
      return rows.map((row) {
        final record = LifeRecord.fromMap(Map<String, Object?>.from(row as Map));
        final date = DateTime.tryParse(record.localDate);
        if (record.id.isEmpty || !ids.add(record.id) ||
            !['local', 'private'].contains(record.privacy) ||
            date == null || date.year < 1900 || date.year > 2100 ||
            date.toIso8601String().substring(0, 10) != record.localDate ||
            DateTime.tryParse(record.occurredAt) == null ||
            DateTime.tryParse(record.createdAt) == null ||
            DateTime.tryParse(record.updatedAt) == null ||
            int.tryParse(record.timezone) == null ||
            int.parse(record.timezone).abs() > 840) {
          throw const FormatException('记录格式错误或 ID 重复');
        }
        final d = record.details;
        if ((d.containsKey('repeat') && !TaskRepeat.values.any((r) => r.name == d['repeat'])) ||
            (d.containsKey('reminder_minute') && (d['reminder_minute'] is! int ||
              (d['reminder_minute'] as int) < 0 || (d['reminder_minute'] as int) >= 1440)) ||
            (d.containsKey('repeat_day') && (d['repeat_day'] is! int ||
              (d['repeat_day'] as int) < 1 || (d['repeat_day'] as int) > 31)) ||
            (d.containsKey('next_id') && (d['next_id'] is! String || (d['next_id'] as String).isEmpty))) {
          throw const FormatException('提醒或重复计划设置无效');
        }
        if ((d.containsKey('wish_status') &&
              !WishStatus.values.any((status) => status.name == d['wish_status'])) ||
            (d.containsKey('fulfilled_at') && (d['fulfilled_at'] is! String ||
              DateTime.tryParse(d['fulfilled_at'] as String) == null))) {
          throw const FormatException('愿望状态或实现时间无效');
        }
        if ((d.containsKey('mood') && !['开心', '平静', '一般', '低落', '疲惫'].contains(d['mood'])) ||
            (d.containsKey('auto_title') && d['auto_title'] is! bool) ||
            (d.containsKey('priority') && !['普通', '重要'].contains(d['priority'])) ||
            (d.containsKey('category') && !['生活', '旅行', '成长', '其他'].contains(d['category'])) ||
            (d.containsKey('completed_at') && (d['completed_at'] is! String ||
              DateTime.tryParse(d['completed_at'] as String) == null))) {
          throw const FormatException('记录详细字段无效');
        }
        for (final field in ['weight_grams', 'sets', 'reps']) {
          if (d.containsKey(field) && (d[field] is! int || (d[field] as int) < 0)) {
            throw const FormatException('训练数据格式错误');
          }
        }
        return record;
      }).toList();
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('备份格式错误，未导入任何数据');
    }
  }

  static ({List<LifeRecord> records, FinanceData finance}) decodeBundle(String text) {
    if (utf8.encode(text).length > maxBytes) throw const FormatException('文件超过 10 MB');
    try {
      final data = jsonDecode(text);
      if (data is! Map || data['format'] != 'life_manager_backup') throw const FormatException('备份格式无效');
      if (data['version'] == 1) return (records: decode(text), finance: const FinanceData());
      if (![2, 3].contains(data['version']) || data['finance'] is! Map) throw const FormatException('备份版本或账本格式无效');
      final financeMap = Map<String, Object?>.from(data['finance'] as Map);
      if (data['version'] == 3 && financeMap['budgets'] is! List) throw const FormatException('备份缺少预算列表');
      if (data['version'] == 2 && financeMap.containsKey('budgets')) throw const FormatException('预算需要 v3 备份格式');
      final finance = FinanceData.fromMap(financeMap);
      final records = decode(jsonEncode({...data, 'version': 1}));
      if (finance.count + records.length > maxRecords) throw const FormatException('备份超过 20000 条');
      return (records: records, finance: finance);
    } on FormatException { rethrow; }
    catch (_) { throw const FormatException('账本备份格式错误，未导入任何数据'); }
  }

}
