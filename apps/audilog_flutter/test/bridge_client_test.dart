import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audilog_flutter/bridge_client.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeWorkerProcess implements WorkerProcess {
  FakeWorkerProcess();

  final stdinLines = <String>[];
  final _stdout = StreamController<List<int>>();
  final _stderr = StreamController<List<int>>();
  final _exitCode = Completer<int>();

  @override
  IOSink get stdin => _FakeSink(stdinLines);

  @override
  Stream<List<int>> get stdout => _stdout.stream;

  @override
  Stream<List<int>> get stderr => _stderr.stream;

  @override
  Future<int> get exitCode => _exitCode.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (!_exitCode.isCompleted) {
      _exitCode.complete(-1);
    }
    return true;
  }

  void emitJson(Map<String, Object?> event) {
    _stdout.add(utf8.encode('${jsonEncode(event)}\n'));
  }

  Future<void> close() async {
    await _stdout.close();
    await _stderr.close();
    if (!_exitCode.isCompleted) {
      _exitCode.complete(0);
    }
  }
}

class _FakeSink implements IOSink {
  _FakeSink(this.lines);
  final List<String> lines;

  @override
  Encoding encoding = utf8;

  @override
  void write(Object? object) {
    lines.add(object.toString());
  }

  @override
  void writeln([Object? object = '']) {
    lines.add('${object ?? ''}\n');
  }

  @override
  void add(List<int> data) => lines.add(utf8.decode(data));

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      throw UnimplementedError();

  @override
  Future<void> addStream(Stream<List<int>> stream) =>
      throw UnimplementedError();

  @override
  Future<void> close() async {}

  @override
  Future<void> get done async {}

  @override
  Future<void> flush() async {}

  @override
  void writeAll(Iterable objects, [String separator = '']) =>
      write(objects.join(separator));

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));
}

void main() {
  test('checkReadiness sends command and resolves readiness event', () async {
    final process = FakeWorkerProcess();
    final client = BridgeClient.withStarter(
      (_, __, {workingDirectory, environment}) async => process,
    );

    final future = client.checkReadiness(engine: 'whisper', diarize: false);
    await pumpEventQueue();
    expect(process.stdinLines.single, contains('readiness.check'));
    expect(process.stdinLines.single, contains('"engine":"whisper"'));

    process.emitJson({
      'version': 1,
      'id': 'readiness-1',
      'event': 'readiness.result',
      'payload': {
        'ok': true,
        'checks': [
          {
            'key': 'ffmpeg',
            'label': 'ffmpeg',
            'ok': true,
            'severity': 'required',
            'message': 'ok',
            'hint': '',
          },
        ],
      },
    });

    final readiness = await future;
    expect(readiness.ok, isTrue);
    expect(readiness.checks.single.key, 'ffmpeg');
    await process.close();
  });

  test('startJob streams job events', () async {
    final process = FakeWorkerProcess();
    final client = BridgeClient.withStarter(
      (_, __, {workingDirectory, environment}) async => process,
    );

    final events = <String>[];
    final sub = client.events.listen((event) => events.add(event.event));
    final payloadsFuture = client
        .startJob(
          mediaPaths: ['/tmp/sample.m4a'],
          root: '/tmp',
          outDir: '/tmp/out',
        )
        .toList();
    await pumpEventQueue();

    expect(process.stdinLines.single, contains('job.start'));
    process.emitJson({
      'version': 1,
      'id': 'job-1',
      'event': 'job.started',
      'payload': {
        'kind': 'started',
        'index': 1,
        'total': 1,
        'message': '처리 시작',
        'error': '',
      },
    });
    process.emitJson({
      'version': 1,
      'id': 'job-1',
      'event': 'job.completed',
      'payload': {
        'kind': 'completed',
        'index': 1,
        'total': 1,
        'message': '완료',
        'error': '',
      },
    });

    await process.close();
    final payloads = await payloadsFuture;
    await pumpEventQueue();
    expect(payloads.map((event) => event.kind), ['started', 'completed']);
    expect(events, containsAllInOrder(['job.started', 'job.completed']));
    await sub.cancel();
  });
  test(
    'ProcessBridgeConnection passes environment to worker starter',
    () async {
      String? capturedWorkingDirectory;
      Map<String, String>? capturedEnvironment;
      final process = FakeWorkerProcess();
      final client = BridgeClient.withStarter(
        (_, __, {workingDirectory, environment}) async {
          capturedWorkingDirectory = workingDirectory;
          capturedEnvironment = environment;
          return process;
        },
        workingDirectory: '/worker',
        environment: const {
          'SHERPA_ONNX_SEGMENTATION_MODEL': '/models/seg.onnx',
        },
      );

      final future = client.checkReadiness(engine: 'bogus', diarize: false);
      await pumpEventQueue();
      process.emitJson({
        'version': 1,
        'event': 'readiness.result',
        'payload': {'ok': false, 'checks': []},
      });
      await future;
      await process.close();

      expect(capturedWorkingDirectory, '/worker');
      expect(
        capturedEnvironment,
        containsPair('SHERPA_ONNX_SEGMENTATION_MODEL', '/models/seg.onnx'),
      );
    },
  );
}
