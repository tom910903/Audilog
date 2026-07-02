import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'bridge_event.dart';

typedef WorkerStarter =
    Future<WorkerProcess> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
    });

abstract class WorkerProcess {
  IOSink get stdin;
  Stream<List<int>> get stdout;
  Stream<List<int>> get stderr;
  Future<int> get exitCode;
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]);
}

class _DartWorkerProcess implements WorkerProcess {
  _DartWorkerProcess(this._process);

  final Process _process;

  @override
  IOSink get stdin => _process.stdin;

  @override
  Stream<List<int>> get stdout => _process.stdout;

  @override
  Stream<List<int>> get stderr => _process.stderr;

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) =>
      _process.kill(signal);
}

Future<WorkerProcess> _startWorkerProcess(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
}) async {
  return _DartWorkerProcess(
    await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
    ),
  );
}

class BridgeCommandRequest {
  const BridgeCommandRequest({
    required this.command,
    required this.payload,
    this.id,
  });

  final String command;
  final Map<String, Object?> payload;
  final String? id;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      if (id != null) 'id': id,
      'command': command,
      'payload': payload,
    };
  }
}

abstract class BridgeConnection {
  Stream<BridgeEvent> send(BridgeCommandRequest request);
}

class ProcessBridgeConnection implements BridgeConnection {
  const ProcessBridgeConnection({
    this.executable = 'python3',
    this.arguments = const <String>['bridge_worker.py'],
    this.workingDirectory,
    WorkerStarter? starter,
  }) : _starter = starter ?? _startWorkerProcess;

  const ProcessBridgeConnection.withStarter(
    WorkerStarter starter, {
    this.executable = 'python3',
    this.arguments = const <String>['bridge_worker.py'],
    this.workingDirectory,
  }) : _starter = starter;

  final String executable;
  final List<String> arguments;
  final String? workingDirectory;
  final WorkerStarter _starter;

  @override
  Stream<BridgeEvent> send(BridgeCommandRequest request) async* {
    final process = await _starter(
      executable,
      arguments,
      workingDirectory: workingDirectory,
    );
    final stderrBuffer = StringBuffer();
    final stderrDone = process.stderr
        .transform(utf8.decoder)
        .listen(stderrBuffer.write)
        .asFuture<void>();

    process.stdin.writeln(jsonEncode(request.toJson()));
    await process.stdin.flush();
    await process.stdin.close();

    await for (final line
        in process.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (line.trim().isEmpty) {
        continue;
      }
      yield BridgeEvent.fromJsonLine(line);
    }

    final exitCode = await process.exitCode;
    await stderrDone.catchError((Object _) {});
    if (exitCode != 0) {
      final diagnostics = stderrBuffer.toString().trim();
      throw ProcessException(
        executable,
        arguments,
        diagnostics.isEmpty ? 'Bridge worker failed' : diagnostics,
        exitCode,
      );
    }
  }
}

class ReadinessCheckModel {
  const ReadinessCheckModel({
    required this.key,
    required this.label,
    required this.ok,
    required this.severity,
    required this.message,
    required this.hint,
  });

  final String key;
  final String label;
  final bool ok;
  final String severity;
  final String message;
  final String hint;

  factory ReadinessCheckModel.fromJson(Map<String, Object?> json) {
    final key = json['key'];
    final label = json['label'];
    final ok = json['ok'];
    final severity = json['severity'];
    final message = json['message'];
    final hint = json['hint'];
    if (key is! String ||
        label is! String ||
        ok is! bool ||
        severity is! String ||
        message is! String ||
        hint is! String) {
      throw const FormatException('Invalid readiness check payload');
    }
    return ReadinessCheckModel(
      key: key,
      label: label,
      ok: ok,
      severity: severity,
      message: message,
      hint: hint,
    );
  }
}

class ReadinessResult {
  const ReadinessResult({required this.ok, required this.checks});

  final bool ok;
  final List<ReadinessCheckModel> checks;

  factory ReadinessResult.fromBridgeEvent(BridgeEvent event) {
    if (event.event != 'readiness.result') {
      throw FormatException(
        'Expected readiness.result event, got ${event.event}',
      );
    }
    final ok = event.payload['ok'];
    final rawChecks = event.payload['checks'];
    if (ok is! bool || rawChecks is! List) {
      throw const FormatException('Invalid readiness result payload');
    }
    return ReadinessResult(
      ok: ok,
      checks: rawChecks
          .map((Object? value) {
            if (value is! Map<String, Object?>) {
              throw const FormatException('Invalid readiness check item');
            }
            return ReadinessCheckModel.fromJson(value);
          })
          .toList(growable: false),
    );
  }
}

class BridgeClient {
  BridgeClient({required BridgeConnection connection})
    : _connection = connection;

  factory BridgeClient.withStarter(
    WorkerStarter starter, {
    String executable = 'python3',
    List<String> arguments = const <String>['bridge_worker.py'],
    String? workingDirectory,
  }) {
    return BridgeClient(
      connection: ProcessBridgeConnection.withStarter(
        starter,
        executable: executable,
        arguments: arguments,
        workingDirectory: workingDirectory,
      ),
    );
  }

  final BridgeConnection _connection;
  final StreamController<BridgeEvent> _eventsController =
      StreamController<BridgeEvent>.broadcast();

  Stream<BridgeEvent> get events => _eventsController.stream;

  Future<ReadinessResult> checkReadiness({
    required String engine,
    required bool diarize,
  }) async {
    final events = _connection.send(
      BridgeCommandRequest(
        id: 'readiness-${DateTime.now().microsecondsSinceEpoch}',
        command: 'readiness.check',
        payload: <String, Object?>{'engine': engine, 'diarize': diarize},
      ),
    );
    await for (final event in events) {
      _eventsController.add(event);
      if (event.event == 'readiness.result') {
        return ReadinessResult.fromBridgeEvent(event);
      }
      if (event.event == 'fatal') {
        throw StateError('${event.payload['error']}');
      }
    }
    throw StateError('readiness.result event was not received');
  }

  Stream<JobEventPayload> startJob({
    required List<String> mediaPaths,
    required String root,
    required String outDir,
    required String engine,
    bool diarize = false,
    String language = 'Korean',
    String task = 'transcribe',
    String outputFormat = 'txt',
  }) async* {
    final payload = <String, Object?>{
      'media_paths': mediaPaths,
      'root': root,
      'out_dir': outDir,
      'engine': engine,
      'diarize': diarize,
      'language': language,
      'task': task,
      'output_format': outputFormat,
    };
    await for (final event in _connection.send(
      BridgeCommandRequest(
        id: 'job-${DateTime.now().microsecondsSinceEpoch}',
        command: 'job.start',
        payload: payload,
      ),
    )) {
      _eventsController.add(event);
      if (event.event == 'fatal') {
        throw StateError('${event.payload['error']}');
      }
      if (event.isJobEvent) {
        yield JobEventPayload.fromBridgeEvent(event);
      }
    }
  }
}
