import 'package:audilog_flutter/bridge_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'ProcessBridgeConnection reads readiness result from real Python worker',
    () async {
      final client = BridgeClient(
        connection: const ProcessBridgeConnection(
          executable: 'python3',
          arguments: ['bridge_worker.py'],
          workingDirectory: '../..',
        ),
      );

      final result = await client.checkReadiness(
        engine: 'bogus',
        diarize: false,
      );

      expect(result.ok, isFalse);
      expect(result.checks.map((check) => check.key), contains('engine'));
    },
  );
}
