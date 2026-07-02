import 'dart:io';

import 'package:flutter/foundation.dart';

import 'bridge_client.dart';
import 'bridge_event.dart';

class AudilogController extends ChangeNotifier {
  AudilogController({required this.client});

  final BridgeClient client;

  String engine = 'whisper';
  bool diarize = false;
  String outputDir = 'out';
  String statusMessage = '준비 확인 전';
  bool isCheckingReadiness = false;
  bool isRunning = false;
  bool readinessOk = false;
  List<ReadinessCheckModel> readinessChecks = const <ReadinessCheckModel>[];
  List<String> mediaPaths = const <String>[];
  List<JobEventPayload> jobEvents = const <JobEventPayload>[];
  List<String> outputFiles = const <String>[];

  bool get canStart => readinessOk && mediaPaths.isNotEmpty && !isRunning;

  void setEngine(String value) {
    if (engine == value) {
      return;
    }
    engine = value;
    readinessOk = false;
    statusMessage = '설정 변경됨: 준비 확인 필요';
    notifyListeners();
  }

  void setDiarize(bool value) {
    if (diarize == value) {
      return;
    }
    diarize = value;
    readinessOk = false;
    statusMessage = '설정 변경됨: 준비 확인 필요';
    notifyListeners();
  }

  void setOutputDir(String value) {
    outputDir = value.trim().isEmpty ? 'out' : value.trim();
    notifyListeners();
  }

  void addMediaPath(String value) {
    addMediaPaths(<String>[value]);
  }

  void addMediaPaths(List<String> values) {
    final next = <String>{...mediaPaths};
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        next.add(trimmed);
      }
    }
    mediaPaths = next.toList(growable: false);
    notifyListeners();
  }

  void removeMediaPath(String value) {
    mediaPaths = mediaPaths
        .where((path) => path != value)
        .toList(growable: false);
    notifyListeners();
  }

  Future<void> checkReadiness() async {
    isCheckingReadiness = true;
    statusMessage = '준비 상태 확인 중...';
    notifyListeners();
    try {
      final result = await client.checkReadiness(
        engine: engine,
        diarize: diarize,
      );
      readinessChecks = result.checks;
      readinessOk = result.ok;
      statusMessage = result.ok ? '준비 완료' : '준비 필요';
    } catch (error) {
      readinessOk = false;
      statusMessage = '준비 확인 실패: $error';
    } finally {
      isCheckingReadiness = false;
      notifyListeners();
    }
  }

  Future<void> startJob() async {
    if (!canStart) {
      return;
    }
    isRunning = true;
    jobEvents = const <JobEventPayload>[];
    outputFiles = const <String>[];
    statusMessage = '작업 시작';
    notifyListeners();
    try {
      final root = _rootForMediaPaths(mediaPaths);
      await for (final event in client.startJob(
        mediaPaths: mediaPaths,
        root: root,
        outDir: outputDir,
        engine: engine,
        diarize: diarize,
      )) {
        jobEvents = <JobEventPayload>[...jobEvents, event];
        if (event.message.isNotEmpty) {
          statusMessage = event.message;
        }
        if (event.error.isNotEmpty) {
          statusMessage = event.error;
        }
        if (event.files.isNotEmpty) {
          outputFiles = <String>{
            ...outputFiles,
            ...event.files,
          }.toList(growable: false);
        }
        notifyListeners();
      }
    } catch (error) {
      statusMessage = '작업 실패: $error';
    } finally {
      isRunning = false;
      notifyListeners();
    }
  }

  static String _rootForMediaPaths(List<String> paths) {
    if (paths.isEmpty) {
      return Directory.current.path;
    }
    final first = File(paths.first).absolute;
    return first.parent.path;
  }
}
