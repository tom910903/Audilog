import 'dart:io';

import 'package:flutter/material.dart';

import 'audilog_controller.dart';
import 'audilog_options.dart';
import 'bridge_client.dart';
import 'file_picker_service.dart';
import 'worker_locator.dart';

void main() {
  runApp(AudilogApp(bridgeClient: defaultBridgeClient()));
}

BridgeClient defaultBridgeClient() {
  final workerDirectory = resolveWorkerDirectory(
    envRepoRoot: Platform.environment['AUDILOG_REPO_ROOT'],
    currentDirectory: Directory.current.path,
    resolvedExecutable: Platform.resolvedExecutable,
  );
  final pythonExecutable = resolvePythonExecutable(
    envPython: Platform.environment['PYTHON'],
    currentDirectory: Directory.current.path,
    resolvedExecutable: Platform.resolvedExecutable,
    workerDirectory: workerDirectory,
  );
  final workerEnvironment = resolveWorkerEnvironment(
    baseEnvironment: Platform.environment,
    currentDirectory: Directory.current.path,
    resolvedExecutable: Platform.resolvedExecutable,
    workerDirectory: workerDirectory,
    pythonExecutable: pythonExecutable,
  );
  return BridgeClient(
    connection: ProcessBridgeConnection(
      executable: pythonExecutable,
      arguments: const <String>['bridge_worker.py'],
      workingDirectory: workerDirectory,
      environment: workerEnvironment,
    ),
  );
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
  late final TextEditingController _speakersController;
  late final TextEditingController _whisperxModelController;
  late final TextEditingController _whisperxBatchSizeController;

  AudilogController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _mediaPathController = TextEditingController();
    _outputDirController = TextEditingController(text: controller.outputDir);
    _speakersController = TextEditingController(text: controller.speakers);
    _whisperxModelController = TextEditingController(
      text: controller.whisperxModel,
    );
    _whisperxBatchSizeController = TextEditingController(
      text: controller.whisperxBatchSize,
    );
  }

  @override
  void dispose() {
    _mediaPathController.dispose();
    _outputDirController.dispose();
    _speakersController.dispose();
    _whisperxModelController.dispose();
    _whisperxBatchSizeController.dispose();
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
              _ReadinessCard(
                controller: controller,
                speakersController: _speakersController,
                whisperxModelController: _whisperxModelController,
                whisperxBatchSizeController: _whisperxBatchSizeController,
              ),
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
  const _ReadinessCard({
    required this.controller,
    required this.speakersController,
    required this.whisperxModelController,
    required this.whisperxBatchSizeController,
  });

  final AudilogController controller;
  final TextEditingController speakersController;
  final TextEditingController whisperxModelController;
  final TextEditingController whisperxBatchSizeController;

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
            if (!controller.isRunning) ...[
              const SizedBox(height: 8),
              _SelectableLogText(controller.statusMessage),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _LabeledDropdown(
                  label: '엔진',
                  value: controller.engine,
                  items: const [
                    DropdownMenuItem(value: 'whisper', child: Text('Whisper')),
                    DropdownMenuItem(
                      value: 'whisperx',
                      child: Text('WhisperX'),
                    ),
                  ],
                  onChanged: controller.setEngine,
                ),
                _LabeledDropdown(
                  label: '언어',
                  value: controller.language,
                  items: AudilogOptions.languages
                      .map(
                        (language) => DropdownMenuItem(
                          value: language,
                          child: Text(language),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: controller.setLanguage,
                ),
                _LabeledDropdown(
                  label: '작업',
                  value: controller.task,
                  items: const [
                    DropdownMenuItem(
                      value: 'transcribe',
                      child: Text('transcribe'),
                    ),
                    DropdownMenuItem(
                      value: 'translate',
                      child: Text('translate'),
                    ),
                  ],
                  onChanged: controller.setTask,
                ),
                _LabeledDropdown(
                  label: '출력 형식',
                  value: controller.outputFormat,
                  items: const [
                    DropdownMenuItem(value: 'txt', child: Text('txt')),
                    DropdownMenuItem(value: 'srt', child: Text('srt')),
                    DropdownMenuItem(value: 'vtt', child: Text('vtt')),
                    DropdownMenuItem(value: 'tsv', child: Text('tsv')),
                    DropdownMenuItem(value: 'json', child: Text('json')),
                    DropdownMenuItem(value: 'all', child: Text('all')),
                  ],
                  onChanged: controller.setOutputFormat,
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('원본/추출 오디오 보관'),
              subtitle: const Text('TUI의 Keep Audio 옵션과 동일합니다.'),
              value: controller.keepAudio,
              onChanged: controller.setKeepAudio,
            ),
            if (controller.engine == 'whisperx') ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('화자 분리 사용'),
                subtitle: const Text('WhisperX/sherpa 설정이 필요합니다.'),
                value: controller.diarize,
                onChanged: controller.setDiarize,
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('WhisperX 고급 설정'),
                subtitle: const Text('모델, 장치, compute type, batch size, 화자 수'),
                children: [
                  TextField(
                    key: const Key('speakersField'),
                    controller: speakersController,
                    decoration: const InputDecoration(
                      labelText: '화자 수',
                      hintText: 'auto 또는 2',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: controller.setSpeakers,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('whisperxModelField'),
                    controller: whisperxModelController,
                    decoration: const InputDecoration(
                      labelText: 'WhisperX 모델',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: controller.setWhisperxModel,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      _LabeledDropdown(
                        label: '장치',
                        value: controller.whisperxDevice,
                        items: const [
                          DropdownMenuItem(value: 'auto', child: Text('auto')),
                          DropdownMenuItem(value: 'cpu', child: Text('cpu')),
                          DropdownMenuItem(value: 'cuda', child: Text('cuda')),
                          DropdownMenuItem(value: 'mps', child: Text('mps')),
                        ],
                        onChanged: controller.setWhisperxDevice,
                      ),
                      _LabeledDropdown(
                        label: 'Compute type',
                        value: controller.whisperxComputeType,
                        items: const [
                          DropdownMenuItem(value: 'auto', child: Text('auto')),
                          DropdownMenuItem(
                            value: 'float16',
                            child: Text('float16'),
                          ),
                          DropdownMenuItem(
                            value: 'float32',
                            child: Text('float32'),
                          ),
                          DropdownMenuItem(value: 'int8', child: Text('int8')),
                        ],
                        onChanged: controller.setWhisperxComputeType,
                      ),
                      SizedBox(
                        width: 180,
                        child: TextField(
                          key: const Key('whisperxBatchSizeField'),
                          controller: whisperxBatchSizeController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Batch size',
                            hintText: '예: 8',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: controller.setWhisperxBatchSize,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
            for (final check in controller.readinessChecks)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  check.ok ? Icons.check_circle_outline : Icons.error_outline,
                ),
                title: Text(check.label),
                subtitle: _SelectableLogText(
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

class _SelectableLogText extends StatelessWidget {
  const _SelectableLogText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SelectableText(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontFamily: text.contains('Exception') || text.contains('Traceback')
            ? 'monospace'
            : null,
      ),
    );
  }
}

class _LabeledDropdown extends StatelessWidget {
  const _LabeledDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      child: DropdownButtonFormField<String>(
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: items,
        onChanged: (next) {
          if (next != null) {
            onChanged(next);
          }
        },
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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  key: const Key('addMediaButton'),
                  onPressed: _addMediaPath,
                  child: const Text('경로 추가'),
                ),
                OutlinedButton.icon(
                  key: const Key('pickMediaButton'),
                  onPressed: _pickMediaFiles,
                  icon: const Icon(Icons.audio_file),
                  label: const Text('파일 선택'),
                ),
                OutlinedButton.icon(
                  key: const Key('pickFolderButton'),
                  onPressed: _pickMediaFolder,
                  icon: const Icon(Icons.folder_open),
                  label: const Text('폴더 선택'),
                ),
                TextButton(
                  key: const Key('clearMediaButton'),
                  onPressed: controller.mediaPaths.isEmpty
                      ? null
                      : controller.clearMediaPaths,
                  child: const Text('목록 비우기'),
                ),
                SizedBox(
                  width: 320,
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

  Future<void> _addMediaPath() async {
    await controller.addInputPath(mediaPathController.text);
    mediaPathController.clear();
  }

  Future<void> _pickMediaFiles() async {
    final paths = await filePickerService.pickMediaFiles();
    await controller.addInputPaths(paths);
  }

  Future<void> _pickMediaFolder() async {
    final path = await filePickerService.pickMediaFolder();
    if (path != null) {
      await controller.addInputPath(path);
    }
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
            if (controller.isRunning || controller.jobEvents.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      key: const Key('jobProgressBar'),
                      value: controller.progressFraction,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    controller.progressPercentLabel,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  Text(controller.elapsedLabel),
                  Text(controller.remainingLabel),
                  SelectableText(controller.progressDetailLabel),
                ],
              ),
              const SizedBox(height: 8),
            ],
            _SelectableLogText(controller.statusMessage),
            const SizedBox(height: 12),
            for (final event in controller.jobEvents)
              if (event.kind == 'failed' || event.kind == 'completed')
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    event.kind == 'failed'
                        ? Icons.error_outline
                        : Icons.task_alt,
                  ),
                  title: Text(event.displayPath ?? event.kind),
                  subtitle: _SelectableLogText(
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
                  title: _SelectableLogText(file),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
