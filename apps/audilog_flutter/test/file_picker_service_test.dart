import 'package:audilog_flutter/file_picker_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'FilePickerService reads selected paths from platform channel',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(audilogFilePickerChannel, null),
      );
      messenger.setMockMethodCallHandler(audilogFilePickerChannel, (
        MethodCall call,
      ) async {
        expect(call.method, 'pickMediaFiles');
        return <String>['/tmp/a.m4a', '/tmp/b.mp4'];
      });

      final paths = await const FilePickerService().pickMediaFiles();

      expect(paths, ['/tmp/a.m4a', '/tmp/b.mp4']);
    },
  );

  test(
    'FilePickerService treats cancelled file picker as an empty selection',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(audilogFilePickerChannel, null),
      );
      messenger.setMockMethodCallHandler(
        audilogFilePickerChannel,
        (MethodCall call) async => null,
      );

      final paths = await const FilePickerService().pickMediaFiles();

      expect(paths, isEmpty);
    },
  );

  test(
    'FilePickerService reads a selected folder path from platform channel',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(audilogFilePickerChannel, null),
      );
      messenger.setMockMethodCallHandler(audilogFilePickerChannel, (
        MethodCall call,
      ) async {
        expect(call.method, 'pickMediaFolder');
        return '/tmp/media-folder';
      });

      final path = await const FilePickerService().pickMediaFolder();

      expect(path, '/tmp/media-folder');
    },
  );
}
