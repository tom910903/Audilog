import 'dart:io';

import 'package:audilog_flutter/bridge_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses Python bridge job fixture', () async {
    final fixture = File(
      '../../tests/fixtures/bridge/job.start.fake.response.jsonl',
    );
    final lines = await fixture.readAsLines();

    final events = lines.map(BridgeEvent.fromJsonLine).toList(growable: false);

    expect(events.map((event) => event.event), [
      'job.started',
      'job.completed',
    ]);
    expect(events.every((event) => event.version == 1), isTrue);
    expect(events.every((event) => event.id == 'job-1'), isTrue);

    final completed = JobEventPayload.fromBridgeEvent(events.last);
    expect(completed.kind, 'completed');
    expect(completed.displayPath, 'sample.m4a');
    expect(completed.outputDir, '/tmp/out/sample');
    expect(completed.files, ['/tmp/out/sample/sample.txt']);
  });

  test('rejects invalid bridge event shape', () {
    expect(
      () => BridgeEvent.fromJsonLine('{"event":"job.started","payload":{}}'),
      throwsFormatException,
    );
  });
}
