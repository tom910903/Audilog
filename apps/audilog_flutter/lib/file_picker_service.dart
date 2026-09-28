import 'package:flutter/services.dart';

const MethodChannel audilogFilePickerChannel = MethodChannel('audilog/files');

class FilePickerService {
  const FilePickerService();

  Future<List<String>> pickMediaFiles() async {
    final result = await audilogFilePickerChannel.invokeMethod<List<Object?>>(
      'pickMediaFiles',
    );
    if (result == null) {
      return const <String>[];
    }
    return result.whereType<String>().toList(growable: false);
  }

  Future<String?> pickMediaFolder() async {
    final result = await audilogFilePickerChannel.invokeMethod<String>(
      'pickMediaFolder',
    );
    final trimmed = result?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }
}
