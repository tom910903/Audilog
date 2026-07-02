import 'package:audilog_flutter/audilog_controller.dart';
import 'package:audilog_flutter/bridge_client.dart';
import 'package:audilog_flutter/bridge_event.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeBridgeConnection implements BridgeConnection {
  final List<BridgeEvent> readinessEvents;
  final List<BridgeEvent> jobEvents;
  final List<BridgeCommandRequest> requests = [];

  FakeBridgeConnection({
    required this.readinessEvents,
    required this.jobEvents,
  });

  @override
  Stream<BridgeEvent> send(BridgeCommandRequest request) {
    requests.add(request);
    if (request.command == 'readiness.check') {
      return Stream<BridgeEvent>.fromIterable(readinessEvents);
    }
    return Stream<BridgeEvent>.fromIterable(jobEvents);
  }
}

void main() {
  test('controller loads readiness and tracks selected media', () async {
    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: [
            BridgeEvent.fromJsonLine(
              '{"version":1,"event":"readiness.result","payload":{"ok":true,"checks":[{"key":"ffmpeg","label":"ffmpeg","ok":true,"severity":"required","message":"ffmpeg 사용 가능","hint":""}]}}',
            ),
          ],
          jobEvents: const [],
        ),
      ),
    );

    await controller.checkReadiness();
    controller.addMediaPath('/tmp/sample.m4a');

    expect(controller.readinessOk, isTrue);
    expect(controller.readinessChecks.single.key, 'ffmpeg');
    expect(controller.mediaPaths, ['/tmp/sample.m4a']);
    expect(controller.canStart, isTrue);
  });

  test('controller records job progress and output files', () async {
    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: [
            BridgeEvent.fromJsonLine(
              '{"version":1,"event":"readiness.result","payload":{"ok":true,"checks":[]}}',
            ),
          ],
          jobEvents: [
            BridgeEvent.fromJsonLine(
              '{"version":1,"event":"job.started","payload":{"kind":"started","index":1,"total":1,"message":"처리 시작","error":"","job":{"display_path":"sample.m4a","media_path":"/tmp/sample.m4a","root":"/tmp"}}}',
            ),
            BridgeEvent.fromJsonLine(
              '{"version":1,"event":"job.completed","payload":{"kind":"completed","index":1,"total":1,"message":"완료","error":"","job":{"display_path":"sample.m4a","media_path":"/tmp/sample.m4a","root":"/tmp"},"result":{"output_dir":"/tmp/out/sample","files":["/tmp/out/sample/sample.txt"]}}}',
            ),
          ],
        ),
      ),
    );

    await controller.checkReadiness();
    controller.addMediaPath('/tmp/sample.m4a');
    await controller.startJob();

    expect(controller.isRunning, isFalse);
    expect(controller.jobEvents.map((event) => event.kind), [
      'started',
      'completed',
    ]);
    expect(controller.outputFiles, ['/tmp/out/sample/sample.txt']);
    expect(controller.statusMessage, '완료');
  });
}
