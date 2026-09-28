import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'local macOS MVP is unsandboxed so it can launch Python worker and media tools',
    () {
      for (final file in [
        File('macos/Runner/DebugProfile.entitlements'),
        File('macos/Runner/Release.entitlements'),
      ]) {
        final contents = file.readAsStringSync();
        expect(
          contents,
          isNot(
            contains('<key>com.apple.security.app-sandbox</key>\n\t<true/>'),
          ),
        );
      }
    },
  );
}
