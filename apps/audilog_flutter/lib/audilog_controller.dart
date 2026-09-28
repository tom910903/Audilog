import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'bridge_client.dart';
import 'bridge_event.dart';
import 'media_discovery.dart';

typedef Clock = DateTime Function();

class AudilogController extends ChangeNotifier {
  AudilogController({
    required this.client,
    Clock? now,
    String? defaultOutputDir,
  }) : _now = now ?? DateTime.now,
       outputDir = defaultOutputDir ?? _defaultOutputDir();

  final BridgeClient client;
  final Clock _now;
  DateTime? _jobStartedAt;
  DateTime? _jobEndedAt;
  Timer? _progressTicker;
  Duration? _lastRemainingEstimate;

  String engine = 'whisper';
  String language = 'Korean';
  String task = 'transcribe';
  String outputFormat = 'txt';
  bool keepAudio = false;
  bool diarize = false;
  String speakers = '';
  String whisperxModel = 'large-v2';
  String whisperxDevice = 'auto';
  String whisperxComputeType = 'auto';
  String whisperxBatchSize = '';
  String outputDir;
  String statusMessage = '준비 확인 전';
  bool isCheckingReadiness = false;
  bool isRunning = false;
  bool readinessOk = false;
  List<ReadinessCheckModel> readinessChecks = const <ReadinessCheckModel>[];
  List<String> mediaPaths = const <String>[];
  List<JobEventPayload> jobEvents = const <JobEventPayload>[];
  List<String> outputFiles = const <String>[];

  bool get canStart => mediaPaths.isNotEmpty && !isRunning;

  double get progressFraction {
    final total = _progressTotal;
    if (total <= 0) {
      return 0;
    }
    final latestByIndex = <int, JobEventPayload>{};
    for (final event in jobEvents) {
      if (event.index > 0) {
        latestByIndex[event.index] = event;
      }
    }
    var sum = 0.0;
    for (var index = 1; index <= total; index += 1) {
      sum += _perJobProgress(latestByIndex[index], elapsed: _elapsedDuration);
    }
    return (sum / total).clamp(0.0, 1.0);
  }

  String get progressPercentLabel => '${(progressFraction * 100).round()}%';

  String get elapsedLabel {
    final elapsed = _elapsedDuration;
    if (elapsed == null) {
      return '경과 00:00';
    }
    return '경과 ${_formatDuration(elapsed)}';
  }

  String get remainingLabel {
    final remaining = _stableRemainingDuration;
    if (remaining == null) {
      if (!isRunning) {
        return progressFraction >= 1 ? '남은 00:00' : '남은 시간 계산 전';
      }
      return '남은 시간 계산 중';
    }
    if (remaining.inSeconds <= 2) {
      return '마무리 중';
    }
    return '남은 ${_formatDuration(remaining)}';
  }

  @visibleForTesting
  Duration? get remainingDurationForTest => _stableRemainingDuration;

  String get progressDetailLabel {
    final latest = jobEvents.isEmpty ? null : jobEvents.last;
    final total = _progressTotal;
    if (latest == null || total <= 0) {
      return '대기 중';
    }
    final current = latest.index <= 0 ? 1 : latest.index;
    final file = latest.displayPath ?? '작업';
    if (latest.error.isNotEmpty) {
      return total > 1 ? '$current/$total · $file · 실패' : '$file · 실패';
    }
    if (total <= 1) {
      return file;
    }
    return '$current/$total · $file';
  }

  void setEngine(String value) {
    if (engine == value) {
      return;
    }
    engine = value;
    if (engine != 'whisperx') {
      diarize = false;
    }
    readinessOk = false;
    statusMessage = '설정 변경됨: 준비 확인 필요';
    notifyListeners();
  }

  void setLanguage(String value) {
    if (language == value) {
      return;
    }
    language = value;
    notifyListeners();
  }

  void setTask(String value) {
    if (task == value) {
      return;
    }
    task = value;
    notifyListeners();
  }

  void setOutputFormat(String value) {
    if (outputFormat == value) {
      return;
    }
    outputFormat = value;
    notifyListeners();
  }

  void setKeepAudio(bool value) {
    if (keepAudio == value) {
      return;
    }
    keepAudio = value;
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

  void setSpeakers(String value) {
    speakers = value.trim();
    notifyListeners();
  }

  void setWhisperxModel(String value) {
    whisperxModel = value.trim().isEmpty ? 'large-v2' : value.trim();
    notifyListeners();
  }

  void setWhisperxDevice(String value) {
    if (whisperxDevice == value) {
      return;
    }
    whisperxDevice = value;
    notifyListeners();
  }

  void setWhisperxComputeType(String value) {
    if (whisperxComputeType == value) {
      return;
    }
    whisperxComputeType = value;
    notifyListeners();
  }

  void setWhisperxBatchSize(String value) {
    whisperxBatchSize = value.trim();
    notifyListeners();
  }

  void setOutputDir(String value) {
    outputDir = value.trim().isEmpty ? 'out' : value.trim();
    notifyListeners();
  }

  void addMediaPath(String value) {
    addMediaPaths(<String>[value]);
  }

  Future<void> addInputPath(String value) async {
    final discovered = await MediaDiscovery.discover(<String>[value]);
    if (discovered.isEmpty) {
      statusMessage = '지원되는 미디어를 찾지 못했습니다';
      notifyListeners();
      return;
    }
    addMediaPaths(discovered);
  }

  Future<void> addInputPaths(List<String> values) async {
    final discovered = await MediaDiscovery.discover(values);
    if (discovered.isEmpty) {
      statusMessage = '지원되는 미디어를 찾지 못했습니다';
      notifyListeners();
      return;
    }
    addMediaPaths(discovered);
  }

  void addMediaPaths(List<String> values) {
    final next = <String>{...mediaPaths};
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        next.add(trimmed);
      }
    }
    mediaPaths = next.toList(
      growable: false,
    )..sort((left, right) => left.toLowerCase().compareTo(right.toLowerCase()));
    statusMessage = '선택된 미디어 ${mediaPaths.length}개';
    notifyListeners();
  }

  void clearMediaPaths() {
    if (mediaPaths.isEmpty) {
      return;
    }
    mediaPaths = const <String>[];
    statusMessage = '선택된 미디어 없음';
    notifyListeners();
  }

  void removeMediaPath(String value) {
    mediaPaths = mediaPaths
        .where((path) => path != value)
        .toList(growable: false);
    statusMessage = mediaPaths.isEmpty
        ? '선택된 미디어 없음'
        : '선택된 미디어 ${mediaPaths.length}개';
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
      statusMessage = '준비 확인 실패: ${_friendlyProcessError(error)}';
    } finally {
      isCheckingReadiness = false;
      notifyListeners();
    }
  }

  Future<void> startJob() async {
    if (!canStart) {
      return;
    }
    if (!readinessOk) {
      await checkReadiness();
      if (!readinessOk || mediaPaths.isEmpty || isRunning) {
        return;
      }
    }
    isRunning = true;
    _jobStartedAt = _now();
    _jobEndedAt = null;
    _lastRemainingEstimate = null;
    _startProgressTicker();
    _startProgressTicker();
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
        language: language,
        task: task,
        outputFormat: outputFormat,
        keepAudio: keepAudio,
        diarize: diarize,
        speakers: speakers,
        whisperxModel: whisperxModel,
        whisperxDevice: whisperxDevice,
        whisperxComputeType: whisperxComputeType,
        whisperxBatchSize: _parsedWhisperxBatchSize(),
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
      statusMessage = '작업 실패: ${_friendlyProcessError(error)}';
    } finally {
      isRunning = false;
      _jobEndedAt = _now();
      _stopProgressTicker();
      notifyListeners();
    }
  }

  @visibleForTesting
  void markJobStartedForTest() {
    isRunning = true;
    _jobStartedAt = _now();
    _jobEndedAt = null;
    _lastRemainingEstimate = null;
    _startProgressTicker();
  }

  Duration? get _stableRemainingDuration {
    if (!isRunning) {
      return progressFraction >= 1 ? Duration.zero : null;
    }
    final elapsed = _elapsedDuration;
    final progress = progressFraction;
    if (elapsed == null || progress <= 0.01) {
      return null;
    }
    final rawSeconds =
        elapsed.inMilliseconds / 1000 * (1 - progress) / progress;
    final raw = Duration(seconds: math.max(0, rawSeconds.round()));
    final previous = _lastRemainingEstimate;
    final stable = previous == null || raw <= previous ? raw : previous;
    _lastRemainingEstimate = stable;
    return stable;
  }

  int get _progressTotal {
    if (jobEvents.isNotEmpty) {
      return jobEvents.map((event) => event.total).fold<int>(0, math.max);
    }
    return mediaPaths.length;
  }

  Duration? get _elapsedDuration {
    final started = _jobStartedAt;
    if (started == null) {
      return null;
    }
    final end = isRunning ? _now() : (_jobEndedAt ?? _now());
    final elapsed = end.difference(started);
    return elapsed.isNegative ? Duration.zero : elapsed;
  }

  void _startProgressTicker() {
    _progressTicker?.cancel();
    _progressTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isRunning) {
        _stopProgressTicker();
        return;
      }
      notifyListeners();
    });
  }

  void _stopProgressTicker() {
    _progressTicker?.cancel();
    _progressTicker = null;
  }

  @override
  void dispose() {
    _stopProgressTicker();
    super.dispose();
  }

  static double _perJobProgress(JobEventPayload? event, {Duration? elapsed}) {
    if (event == null) {
      return 0;
    }
    switch (event.kind) {
      case 'completed':
      case 'failed':
      case 'cancelled':
        return 1;
      case 'started':
        return 0.05;
      case 'status':
        return _interpolatedStageProgress(event.message, elapsed);
      case 'queued':
        return 0;
      default:
        return 0;
    }
  }

  static double _interpolatedStageProgress(String message, Duration? elapsed) {
    final base = _stageProgress(message);
    final cap = _stageCap(message);
    if (elapsed == null || elapsed <= Duration.zero || cap <= base) {
      return base;
    }
    final seconds = elapsed.inMilliseconds / 1000;
    final smoothing = 1 - math.exp(-seconds / 90);
    return (base + (cap - base) * smoothing).clamp(base, cap);
  }

  static double _stageProgress(String message) {
    if (message.contains('화자 라벨')) {
      return 0.9;
    }
    if (message.contains('sherpa') || message.contains('화자 구분')) {
      return 0.8;
    }
    if (message.contains('WhisperX') || message.contains('Whisper 전사')) {
      return 0.55;
    }
    if (message.contains('오디오') || message.contains('WAV')) {
      return 0.15;
    }
    return 0.25;
  }

  static double _stageCap(String message) {
    if (message.contains('화자 라벨')) {
      return 0.97;
    }
    if (message.contains('sherpa') || message.contains('화자 구분')) {
      return 0.92;
    }
    if (message.contains('WhisperX') || message.contains('Whisper 전사')) {
      return 0.88;
    }
    if (message.contains('오디오') || message.contains('WAV')) {
      return 0.45;
    }
    return 0.6;
  }

  static String _formatDuration(Duration duration) {
    final totalSeconds = math.max(0, duration.inSeconds);
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    String two(int value) => value.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:${two(minutes)}:${two(seconds)}';
    }
    return '${two(minutes)}:${two(seconds)}';
  }

  int? _parsedWhisperxBatchSize() {
    final raw = whisperxBatchSize.trim();
    if (raw.isEmpty) {
      return null;
    }
    final parsed = int.tryParse(raw);
    if (parsed == null || parsed <= 0) {
      return null;
    }
    return parsed;
  }

  static String _defaultOutputDir() {
    final home = Platform.environment['HOME'];
    if (home != null && home.trim().isNotEmpty) {
      return '${home.trim()}/Documents/Audilog/out';
    }
    return Directory.current.absolute.uri.resolve('out').toFilePath();
  }

  static String _friendlyProcessError(Object error) {
    final message = error.toString();
    if (message.contains('Operation not permitted') &&
        message.contains('bridge_worker.py')) {
      return 'macOS 권한 때문에 Python worker를 실행할 수 없습니다. 앱을 다시 빌드하거나 sandbox entitlement를 확인하세요. 원본: $message';
    }
    return message;
  }

  static String _rootForMediaPaths(List<String> paths) {
    if (paths.isEmpty) {
      return Directory.current.path;
    }
    final first = File(paths.first).absolute;
    return first.parent.path;
  }
}
