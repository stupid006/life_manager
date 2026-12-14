import '../domain/life_record.dart';

abstract interface class RecordStore {
  Future<List<LifeRecord>> listRecords();
  Future<void> saveRecord(LifeRecord record);
  Future<String?> readSetting(String key);
  Future<void> writeSetting(String key, String value);
}
