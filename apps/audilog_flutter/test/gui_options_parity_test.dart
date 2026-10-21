import 'dart:io';

import 'package:audilog_flutter/audilog_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Flutter language options match Python app_config LANGUAGES exactly',
    () {
      final appConfig = File(
        '../../audilog/core/app_config.py',
      ).readAsStringSync();
      final languageBlock = RegExp(
        r'LANGUAGES = \[(.*?)\]',
        dotAll: true,
      ).firstMatch(appConfig)!.group(1)!;
      final pythonLanguages = RegExp(r'\("([^"]+)",\s*"[^"]+"\)')
          .allMatches(languageBlock)
          .map((match) => match.group(1)!)
          .toList(growable: false);

      expect(AudilogOptions.languages, pythonLanguages);
      expect(AudilogOptions.languages, isNot(contains('auto')));
    },
  );
}
