import 'package:flutter/services.dart';

abstract interface class BackupFiles {
  Future<bool> save(String text);
  Future<String?> pick();
}

class AndroidBackupFiles implements BackupFiles {
  static const _channel = MethodChannel('life_manager/backup');

  @override
  Future<bool> save(String text) async =>
      await _channel.invokeMethod<bool>('save', {'text': text}) ?? false;

  @override
  Future<String?> pick() => _channel.invokeMethod<String>('pick');
}
