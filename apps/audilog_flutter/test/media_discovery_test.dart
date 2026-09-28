import 'dart:io';

import 'package:audilog_flutter/media_discovery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('discovers supported media recursively and sorts paths', () async {
    final root = await Directory.systemTemp.createTemp('audilog_media_');
    addTearDown(() => root.delete(recursive: true));
    await File('${root.path}/b.mp4').writeAsString('video');
    await Directory('${root.path}/nested').create();
    await File('${root.path}/nested/a.M4A').writeAsString('audio');
    await File('${root.path}/nested/notes.txt').writeAsString('ignore');

    final paths = await MediaDiscovery.discover([root.path]);

    expect(paths, ['${root.path}/b.mp4', '${root.path}/nested/a.M4A']);
  });

  test('deduplicates files passed directly and through a folder', () async {
    final root = await Directory.systemTemp.createTemp('audilog_media_');
    addTearDown(() => root.delete(recursive: true));
    final media = File('${root.path}/sample.wav');
    await media.writeAsString('audio');

    final paths = await MediaDiscovery.discover([root.path, media.path]);

    expect(paths, [media.path]);
  });
}
