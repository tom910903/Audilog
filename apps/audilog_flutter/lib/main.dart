import 'dart:io';

import 'package:flutter/material.dart';

import 'audilog_controller.dart';
import 'bridge_client.dart';
import 'file_picker_service.dart';

void main() {
  runApp(AudilogApp(bridgeClient: defaultBridgeClient()));
}

BridgeClient defaultBridgeClient() {
  final repoRoot =
      Platform.environment['AUDILOG_REPO_ROOT'] ?? _defaultRepoRoot();
  return BridgeClient(
    connection: ProcessBridgeConnection(
      executable: Platform.environment['PYTHON'] ?? 'python3',
      arguments: const <String>['bridge_worker.py'],
      workingDirectory: repoRoot,
    ),
  );
}

String _defaultRepoRoot() {
  final current = Directory.current.path;
  if (current.endsWith('apps/audilog_flutter')) {
    return Directory.current.parent.parent.path;
  }
  return current;
}

class AudilogApp extends StatelessWidget {
  const AudilogApp({required this.bridgeClient, super.key});

  final BridgeClient bridgeClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Audilog',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3D63DD)),
        useMaterial3: true,
      ),
      home: AudilogHomePage(
        controller: AudilogController(client: bridgeClient),
      ),
    );
  }
}

class AudilogHomePage extends StatefulWidget {
  const AudilogHomePage({
    required this.controller,
    this.filePickerService = const FilePickerService(),
    super.key,
  });

  final AudilogController controller;
  final FilePickerService filePickerService;

  @override
  State<AudilogHomePage> createState() => _AudilogHomePageState();
}

class _AudilogHomePageState extends State<AudilogHomePage> {
  late final TextEditingController _mediaPathController;
  late final TextEditingController _outputDirController;

  AudilogController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _mediaPathController = TextEditingController();
    _outputDirController = TextEditingController(text: controller.outputDir);
  }

  @override
  void dispose() {
    _mediaPathController.dispose();
    _outputDirController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Audilog')),
          body: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                '첫 번째 전사를 준비합니다',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Flutter 화면은 Python worker의 readiness/job 이벤트를 받아 표시합니다.',
              ),
              const SizedBox(height: 20),
              _ReadinessCard(controller: controller),
              const SizedBox(height: 16),
              _MediaCard(
                controller: controller,
                mediaPathController: _mediaPathController,
                outputDirController: _outputDirController,
                filePickerService: widget.filePickerService,
              ),
              const SizedBox(height: 16),
              _JobCard(controller: controller),
            ],
          ),
        );
      },
    );
  }
}

class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard({required this.controller});

  final AudilogController controller;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  controller.readinessOk
                      ? Icons.check_circle
                      : Icons.info_outline,
                ),
                const SizedBox(width: 8),
                Text('준비 상태', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                FilledButton(
                  key: const Key('checkReadinessButton'),
                  onPressed: controller.isCheckingReadiness
                      ? null
                      : controller.checkReadiness,
                  child: Text(
                    controller.isCheckingReadiness ? '확인 중...' : '준비 상태 확인',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(controller.statusMessage),
            const SizedBox(height: 12),
            DropdownButton<String>(
              value: controller.engine,
              items: const [
                DropdownMenuItem(value: 'whisper', child: Text('Whisper')),
                DropdownMenuItem(value: 'whisperx', child: Text('WhisperX')),
              ],
              onChanged: (value) {
                if (value != null) {
                  controller.setEngine(value);
                }
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('화자 분리 사용'),
              subtitle: const Text('WhisperX/sherpa 설정이 필요합니다.'),
              value: controller.diarize,
              onChanged: controller.setDiarize,
            ),
            for (final check in controller.readinessChecks)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  check.ok ? Icons.check_circle_outline : Icons.error_outline,
                ),
                title: Text(check.label),
                subtitle: Text(
                  check.hint.isEmpty
                      ? check.message
                      : '${check.message}\n${check.hint}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MediaCard extends StatelessWidget {
  const _MediaCard({
    required this.controller,
    required this.mediaPathController,
    required this.outputDirController,
    required this.filePickerService,
  });

  final AudilogController controller;
  final TextEditingController mediaPathController;
  final TextEditingController outputDirController;
  final FilePickerService filePickerService;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('미디어 선택', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              key: const Key('mediaPathField'),
              controller: mediaPathController,
              decoration: const InputDecoration(
                labelText: '미디어 파일 경로',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _addMediaPath(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                FilledButton(
                  key: const Key('addMediaButton'),
                  onPressed: _addMediaPath,
                  child: const Text('미디어 추가'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const Key('pickMediaButton'),
                  onPressed: _pickMediaFiles,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('파일 선택'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('outputDirField'),
                    controller: outputDirController,
                    decoration: const InputDecoration(
                      labelText: '출력 폴더',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: controller.setOutputDir,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (controller.mediaPaths.isEmpty) const Text('아직 선택된 미디어가 없습니다.'),
            for (final path in controller.mediaPaths)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.audio_file_outlined),
                title: Text(path),
                trailing: IconButton(
                  tooltip: '제거',
                  icon: const Icon(Icons.close),
                  onPressed: () => controller.removeMediaPath(path),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _addMediaPath() {
    controller.addMediaPath(mediaPathController.text);
    mediaPathController.clear();
  }

  Future<void> _pickMediaFiles() async {
    final paths = await filePickerService.pickMediaFiles();
    controller.addMediaPaths(paths);
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.controller});

  final AudilogController controller;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('전사 작업', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                FilledButton.icon(
                  key: const Key('startJobButton'),
                  onPressed: controller.canStart ? controller.startJob : null,
                  icon: controller.isRunning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow),
                  label: const Text('전사 시작'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(controller.statusMessage),
            const SizedBox(height: 12),
            for (final event in controller.jobEvents)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  event.kind == 'failed' ? Icons.error_outline : Icons.task_alt,
                ),
                title: Text(event.displayPath ?? event.kind),
                subtitle: Text(
                  event.error.isNotEmpty ? event.error : event.message,
                ),
              ),
            if (controller.outputFiles.isNotEmpty) ...[
              const Divider(),
              Text('생성된 파일', style: Theme.of(context).textTheme.titleMedium),
              for (final file in controller.outputFiles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(file),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
