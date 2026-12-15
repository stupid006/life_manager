import '../domain/life_record.dart';

abstract interface class RecordStore {
  Future<List<LifeRecord>> listRecords();
  Future<void> saveRecord(LifeRecord record);
  Future<void> updateRecord(LifeRecord record);
  Future<void> completeTask(LifeRecord completed, LifeRecord next);
  Future<void> deleteRecord(String id);
  Future<int> importRecords(List<LifeRecord> records);
  Future<String?> readSetting(String key);
  Future<void> writeSetting(String key, String value);
}
