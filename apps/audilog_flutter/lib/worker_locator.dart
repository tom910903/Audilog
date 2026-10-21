import 'dart:io';

const bundledWorkerDirectoryName = 'audilog_worker';
const workerEntrypoint = 'bridge_worker.py';
// Where the macOS .pkg postinstall creates the venv and sherpa models.
const installedRuntimeDirectory = '/Library/Application Support/Audilog';

String resolveWorkerDirectory({
  required String? envRepoRoot,
  required String currentDirectory,
  required String resolvedExecutable,
}) {
  final explicitRoot = envRepoRoot?.trim();
  if (explicitRoot != null && explicitRoot.isNotEmpty) {
    return explicitRoot;
  }

  if (_hasWorker(currentDirectory)) {
    return currentDirectory;
  }

  final current = Directory(currentDirectory);
  if (current.path.endsWith('apps/audilog_flutter')) {
    final repoRoot = current.parent.parent.path;
    if (_hasWorker(repoRoot)) {
      return repoRoot;
    }
  }

  final bundled = _bundledWorkerDirectory(resolvedExecutable);
  if (bundled != null && _hasWorker(bundled)) {
    return bundled;
  }

  return currentDirectory;
}

String resolvePythonExecutable({
  required String? envPython,
  required String currentDirectory,
  required String resolvedExecutable,
  required String workerDirectory,
  String runtimeDirectory = installedRuntimeDirectory,
}) {
  final explicitPython = envPython?.trim();
  if (explicitPython != null && explicitPython.isNotEmpty) {
    return explicitPython;
  }

  for (final root in _candidateRoots(
    currentDirectory,
    resolvedExecutable,
    workerDirectory,
    runtimeDirectory,
  )) {
    final whisperxPython = File('${root.path}/.venv-whisperx/bin/python');
    if (whisperxPython.existsSync()) {
      return whisperxPython.path;
    }
    final localPython = File('${root.path}/.venv/bin/python');
    if (localPython.existsSync()) {
      return localPython.path;
    }
  }

  return 'python3';
}

Map<String, String> resolveWorkerEnvironment({
  required Map<String, String> baseEnvironment,
  required String currentDirectory,
  required String resolvedExecutable,
  required String workerDirectory,
  String? pythonExecutable,
  String runtimeDirectory = installedRuntimeDirectory,
}) {
  final environment = Map<String, String>.from(baseEnvironment);
  _prependUsefulPathEntries(environment, pythonExecutable);

  if (_hasBothSherpaModels(environment)) {
    return environment;
  }

  for (final root in _candidateRoots(
    currentDirectory,
    resolvedExecutable,
    workerDirectory,
    runtimeDirectory,
  )) {
    final segmentation = File(
      '${root.path}/models/sherpa-onnx/segmentation.onnx',
    );
    final embedding = File('${root.path}/models/sherpa-onnx/embedding.onnx');
    if (segmentation.existsSync() && embedding.existsSync()) {
      environment.putIfAbsent(
        'SHERPA_ONNX_SEGMENTATION_MODEL',
        () => segmentation.path,
      );
      environment.putIfAbsent(
        'SHERPA_ONNX_EMBEDDING_MODEL',
        () => embedding.path,
      );
      return environment;
    }
  }

  return environment;
}

bool _hasBothSherpaModels(Map<String, String> environment) {
  return (environment['SHERPA_ONNX_SEGMENTATION_MODEL'] ?? '')
          .trim()
          .isNotEmpty &&
      (environment['SHERPA_ONNX_EMBEDDING_MODEL'] ?? '').trim().isNotEmpty;
}

bool _hasWorker(String directory) {
  return File('$directory/$workerEntrypoint').existsSync();
}

String? _bundledWorkerDirectory(String resolvedExecutable) {
  if (resolvedExecutable.trim().isEmpty) {
    return null;
  }
  final executable = File(resolvedExecutable);
  final contents = executable.parent.parent;
  return '${contents.path}/Resources/$bundledWorkerDirectoryName';
}

Iterable<Directory> _candidateRoots(
  String currentDirectory,
  String resolvedExecutable,
  String workerDirectory,
  String runtimeDirectory,
) sync* {
  final seen = <String>{};
  for (final raw in <String>[
    currentDirectory,
    workerDirectory,
    resolvedExecutable,
  ]) {
    if (raw.trim().isEmpty) {
      continue;
    }
    final start = FileSystemEntity.isDirectorySync(raw)
        ? Directory(raw)
        : File(raw).parent;
    var cursor = start.absolute;
    while (true) {
      if (seen.add(cursor.path)) {
        yield cursor;
      }
      final parent = cursor.parent;
      if (parent.path == cursor.path) {
        break;
      }
      cursor = parent;
    }
  }
  if (seen.add(runtimeDirectory)) {
    yield Directory(runtimeDirectory);
  }
}

void _prependUsefulPathEntries(
  Map<String, String> environment,
  String? pythonExecutable,
) {
  final entries = <String>[];
  final explicitPython = pythonExecutable?.trim();
  if (explicitPython != null && explicitPython.isNotEmpty) {
    entries.add(File(explicitPython).parent.path);
  }
  entries.addAll(const <String>[
    '/opt/homebrew/bin',
    '/usr/local/bin',
    '/usr/bin',
    '/bin',
  ]);

  final existing = environment['PATH'] ?? '';
  entries.addAll(existing.split(':').where((entry) => entry.trim().isNotEmpty));

  final seen = <String>{};
  environment['PATH'] = entries.where(seen.add).join(':');
}
