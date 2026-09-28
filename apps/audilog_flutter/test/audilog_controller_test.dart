import 'dart:io';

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

  test(
    'controller enables start once media is selected before readiness check',
    () {
      final controller = AudilogController(
        client: BridgeClient(
          connection: FakeBridgeConnection(
            readinessEvents: const [],
            jobEvents: const [],
          ),
        ),
      );

      controller.addMediaPath('/tmp/sample.m4a');

      expect(controller.readinessOk, isFalse);
      expect(controller.canStart, isTrue);
    },
  );

  test('startJob checks readiness automatically before processing', () async {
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
              '{"version":1,"event":"job.completed","payload":{"kind":"completed","index":1,"total":1,"message":"완료","error":"","job":{"display_path":"sample.m4a","media_path":"/tmp/sample.m4a","root":"/tmp"},"result":{"output_dir":"/tmp/out/sample","files":["/tmp/out/sample/sample.txt"]}}}',
            ),
          ],
        ),
      ),
    );

    controller.addMediaPath('/tmp/sample.m4a');
    await controller.startJob();

    expect(controller.readinessOk, isTrue);
    expect(controller.outputFiles, ['/tmp/out/sample/sample.txt']);
  });

  test(
    'controller estimates progress percent and remaining time from job events',
    () {
      var now = DateTime(2026, 7, 6, 22, 0, 0);
      final controller = AudilogController(
        client: BridgeClient(
          connection: FakeBridgeConnection(
            readinessEvents: const [],
            jobEvents: const [],
          ),
        ),
        now: () => now,
      );

      controller.markJobStartedForTest();
      now = now.add(const Duration(seconds: 20));
      controller.jobEvents = const [
        JobEventPayload(
          kind: 'status',
          index: 1,
          total: 2,
          message: 'WhisperX 전사/정렬 중...',
          error: '',
          displayPath: 'first.m4a',
        ),
      ];

      expect(controller.progressFraction, greaterThan(0.275));
      expect(controller.progressFraction, lessThan(0.45));
      expect(controller.elapsedLabel, '경과 00:20');
      expect(controller.remainingLabel, startsWith('남은 '));
      expect(controller.remainingLabel, isNot(contains('약')));
      expect(controller.progressDetailLabel, contains('1/2'));
      expect(controller.progressDetailLabel, contains('first.m4a'));
    },
  );

  test('controller interpolates progress while a long stage is running', () {
    var now = DateTime(2026, 7, 6, 22, 0, 0);
    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: const [],
          jobEvents: const [],
        ),
      ),
      now: () => now,
    );

    controller.markJobStartedForTest();
    controller.jobEvents = const [
      JobEventPayload(
        kind: 'status',
        index: 1,
        total: 1,
        message: 'WhisperX 전사/정렬 중...',
        error: '',
        displayPath: 'long.m4a',
      ),
    ];
    final initial = controller.progressFraction;

    now = now.add(const Duration(seconds: 30));
    final later = controller.progressFraction;

    expect(later, greaterThan(initial));
    expect(later, lessThan(0.95));
    expect(controller.elapsedLabel, '경과 00:30');
  });

  test(
    'single-file progress detail omits redundant count and stage message',
    () {
      final controller = AudilogController(
        client: BridgeClient(
          connection: FakeBridgeConnection(
            readinessEvents: const [],
            jobEvents: const [],
          ),
        ),
      );

      controller.jobEvents = const [
        JobEventPayload(
          kind: 'status',
          index: 1,
          total: 1,
          message: 'WhisperX 전사/정렬 중...',
          error: '',
          displayPath: 'long.m4a',
        ),
      ];

      expect(controller.progressDetailLabel, 'long.m4a');
      expect(controller.progressDetailLabel, isNot(contains('1/1')));
      expect(
        controller.progressDetailLabel,
        isNot(contains('WhisperX 전사/정렬 중')),
      );
    },
  );

  test('remaining time does not grow while interpolated progress advances', () {
    var now = DateTime(2026, 7, 6, 22, 0, 0);
    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: const [],
          jobEvents: const [],
        ),
      ),
      now: () => now,
    );

    controller.markJobStartedForTest();
    controller.jobEvents = const [
      JobEventPayload(
        kind: 'status',
        index: 1,
        total: 1,
        message: 'WhisperX 전사/정렬 중...',
        error: '',
        displayPath: 'long.m4a',
      ),
    ];

    now = now.add(const Duration(seconds: 30));
    final first = controller.remainingDurationForTest!;
    now = now.add(const Duration(seconds: 30));
    final second = controller.remainingDurationForTest!;

    expect(second, lessThanOrEqualTo(first));
  });

  test(
    'controller sends an absolute default output directory to the worker',
    () async {
      final connection = FakeBridgeConnection(
        readinessEvents: [
          BridgeEvent.fromJsonLine(
            '{"version":1,"event":"readiness.result","payload":{"ok":true,"checks":[]}}',
          ),
        ],
        jobEvents: [
          BridgeEvent.fromJsonLine(
            '{"version":1,"event":"job.completed","payload":{"kind":"completed","index":1,"total":1,"message":"완료","error":"","job":{"display_path":"sample.m4a","media_path":"/tmp/sample.m4a","root":"/tmp"}}}',
          ),
        ],
      );
      final controller = AudilogController(
        client: BridgeClient(connection: connection),
        defaultOutputDir: '/Users/tester/Documents/Audilog/out',
      );

      controller.addMediaPath('/tmp/sample.m4a');
      await controller.startJob();

      final jobRequest = connection.requests.lastWhere(
        (request) => request.command == 'job.start',
      );
      expect(
        jobRequest.payload['out_dir'],
        '/Users/tester/Documents/Audilog/out',
      );
      expect((jobRequest.payload['out_dir'] as String).startsWith('/'), isTrue);
    },
  );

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

  test('controller expands folder paths into supported media files', () async {
    final root = await Directory.systemTemp.createTemp(
      'audilog_controller_media_',
    );
    addTearDown(() => root.delete(recursive: true));
    await File('${root.path}/clip.mov').writeAsString('video');
    await File('${root.path}/ignore.txt').writeAsString('ignore');

    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: [
            BridgeEvent.fromJsonLine(
              '{"version":1,"event":"readiness.result","payload":{"ok":true,"checks":[]}}',
            ),
          ],
          jobEvents: const [],
        ),
      ),
    );

    await controller.addInputPath(root.path);

    expect(controller.mediaPaths, ['${root.path}/clip.mov']);
    expect(controller.statusMessage, '선택된 미디어 1개');
  });

  test('controller can clear selected media paths', () async {
    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: const [],
          jobEvents: const [],
        ),
      ),
    );

    controller.addMediaPaths(['/tmp/a.m4a', '/tmp/b.mp4']);
    controller.clearMediaPaths();

    expect(controller.mediaPaths, isEmpty);
    expect(controller.canStart, isFalse);
  });
}
