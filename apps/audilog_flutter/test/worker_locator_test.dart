import 'dart:io';

import 'package:audilog_flutter/worker_locator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses explicit AUDILOG_REPO_ROOT when provided', () async {
    final root = await Directory.systemTemp.createTemp('audilog_repo_');
    addTearDown(() => root.delete(recursive: true));

    expect(
      resolveWorkerDirectory(
        envRepoRoot: root.path,
        currentDirectory: '/',
        resolvedExecutable: '/Applications/Audilog.app/Contents/MacOS/Audilog',
      ),
      root.path,
    );
  });

  test('uses bundled worker resources when launched outside repo', () async {
    final appRoot = await Directory.systemTemp.createTemp('Audilog.app_');
    addTearDown(() => appRoot.delete(recursive: true));
    final macos = Directory('${appRoot.path}/Contents/MacOS')
      ..createSync(recursive: true);
    final resources = Directory(
      '${appRoot.path}/Contents/Resources/audilog_worker',
    )..createSync(recursive: true);
    File('${resources.path}/bridge_worker.py').writeAsStringSync('# worker');

    expect(
      resolveWorkerDirectory(
        envRepoRoot: null,
        currentDirectory: '/',
        resolvedExecutable: '${macos.path}/Audilog',
      ),
      resources.path,
    );
  });

  test('keeps repository current directory for development runs', () async {
    final repo = await Directory.systemTemp.createTemp('audilog_dev_repo_');
    addTearDown(() => repo.delete(recursive: true));
    File('${repo.path}/bridge_worker.py').writeAsStringSync('# worker');

    expect(
      resolveWorkerDirectory(
        envRepoRoot: null,
        currentDirectory: repo.path,
        resolvedExecutable:
            '${repo.path}/apps/audilog_flutter/build/macos/Debug/Audilog',
      ),
      repo.path,
    );
  });
  test(
    'prepends selected Python bin and Homebrew locations to worker PATH',
    () async {
      final repo = await Directory.systemTemp.createTemp('audilog_path_repo_');
      addTearDown(() => repo.delete(recursive: true));
      final python = File('${repo.path}/.venv-whisperx/bin/python')
        ..createSync(recursive: true);

      final env = resolveWorkerEnvironment(
        baseEnvironment: const {'PATH': '/usr/bin'},
        currentDirectory: '/',
        resolvedExecutable:
            '${repo.path}/apps/audilog_flutter/build/macos/Build/Products/Release/Audilog.app/Contents/MacOS/Audilog',
        workerDirectory:
            '${repo.path}/apps/audilog_flutter/build/macos/Build/Products/Release/Audilog.app/Contents/Resources/audilog_worker',
        pythonExecutable: python.path,
      );

      final pathParts = env['PATH']!.split(':');
      expect(pathParts.first, '${repo.path}/.venv-whisperx/bin');
      expect(pathParts, contains('/opt/homebrew/bin'));
      expect(pathParts, contains('/usr/local/bin'));
      expect(pathParts, contains('/usr/bin'));
    },
  );

  test(
    'prefers repo WhisperX venv Python discovered from app build path',
    () async {
      final repo = await Directory.systemTemp.createTemp(
        'audilog_runtime_repo_',
      );
      addTearDown(() => repo.delete(recursive: true));
      final python = File('${repo.path}/.venv-whisperx/bin/python')
        ..createSync(recursive: true);
      final executable =
          '${repo.path}/apps/audilog_flutter/build/macos/Build/Products/Release/Audilog.app/Contents/MacOS/Audilog';

      expect(
        resolvePythonExecutable(
          envPython: null,
          currentDirectory: '/',
          resolvedExecutable: executable,
          workerDirectory:
              '${repo.path}/apps/audilog_flutter/build/macos/Build/Products/Release/Audilog.app/Contents/Resources/audilog_worker',
        ),
        python.path,
      );
    },
  );

  test('injects sherpa model paths discovered from repository root', () async {
    final repo = await Directory.systemTemp.createTemp('audilog_models_repo_');
    addTearDown(() => repo.delete(recursive: true));
    final models = Directory('${repo.path}/models/sherpa-onnx')
      ..createSync(recursive: true);
    File('${models.path}/segmentation.onnx').writeAsStringSync('seg');
    File('${models.path}/embedding.onnx').writeAsStringSync('emb');

    final env = resolveWorkerEnvironment(
      baseEnvironment: const {},
      currentDirectory: '/',
      resolvedExecutable:
          '${repo.path}/apps/audilog_flutter/build/macos/Build/Products/Release/Audilog.app/Contents/MacOS/Audilog',
      workerDirectory:
          '${repo.path}/apps/audilog_flutter/build/macos/Build/Products/Release/Audilog.app/Contents/Resources/audilog_worker',
    );

    expect(
      env['SHERPA_ONNX_SEGMENTATION_MODEL'],
      '${models.path}/segmentation.onnx',
    );
    expect(env['SHERPA_ONNX_EMBEDDING_MODEL'], '${models.path}/embedding.onnx');
  });

  test('does not override explicit sherpa model environment', () async {
    final env = resolveWorkerEnvironment(
      baseEnvironment: const {
        'SHERPA_ONNX_SEGMENTATION_MODEL': '/custom/segmentation.onnx',
        'SHERPA_ONNX_EMBEDDING_MODEL': '/custom/embedding.onnx',
      },
      currentDirectory: '/',
      resolvedExecutable: '/Applications/Audilog.app/Contents/MacOS/Audilog',
      workerDirectory:
          '/Applications/Audilog.app/Contents/Resources/audilog_worker',
    );

    expect(env['SHERPA_ONNX_SEGMENTATION_MODEL'], '/custom/segmentation.onnx');
    expect(env['SHERPA_ONNX_EMBEDDING_MODEL'], '/custom/embedding.onnx');
  });

  test('finds pkg-installed runtime venv and sherpa models', () async {
    final runtime = await Directory.systemTemp.createTemp('audilog_runtime_');
    addTearDown(() => runtime.delete(recursive: true));
    final python = File('${runtime.path}/.venv-whisperx/bin/python')
      ..createSync(recursive: true);
    final models = Directory('${runtime.path}/models/sherpa-onnx')
      ..createSync(recursive: true);
    File('${models.path}/segmentation.onnx').writeAsStringSync('seg');
    File('${models.path}/embedding.onnx').writeAsStringSync('emb');
    const executable = '/Applications/Audilog.app/Contents/MacOS/Audilog';
    const workerDirectory =
        '/Applications/Audilog.app/Contents/Resources/audilog_worker';

    expect(
      resolvePythonExecutable(
        envPython: null,
        currentDirectory: '/',
        resolvedExecutable: executable,
        workerDirectory: workerDirectory,
        runtimeDirectory: runtime.path,
      ),
      python.path,
    );
    final env = resolveWorkerEnvironment(
      baseEnvironment: const {},
      currentDirectory: '/',
      resolvedExecutable: executable,
      workerDirectory: workerDirectory,
      runtimeDirectory: runtime.path,
    );
    expect(
      env['SHERPA_ONNX_SEGMENTATION_MODEL'],
      '${models.path}/segmentation.onnx',
    );
  });
}
