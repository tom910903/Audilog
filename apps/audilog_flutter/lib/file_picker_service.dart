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
}
