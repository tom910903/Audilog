import 'package:audilog_flutter/audilog_controller.dart';
import 'package:audilog_flutter/bridge_client.dart';
import 'package:audilog_flutter/bridge_event.dart';
import 'package:audilog_flutter/file_picker_service.dart';
import 'package:audilog_flutter/main.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeBridgeConnection implements BridgeConnection {
  final List<BridgeEvent> readinessEvents;
  final List<BridgeEvent> jobEvents;

  FakeBridgeConnection({
    required this.readinessEvents,
    required this.jobEvents,
  });

  @override
  Stream<BridgeEvent> send(BridgeCommandRequest request) {
    final events = request.command == 'readiness.check'
        ? readinessEvents
        : jobEvents;
    return Stream<BridgeEvent>.fromIterable(events);
  }
}

class _FakeFilePickerService implements FilePickerService {
  const _FakeFilePickerService(this.paths);

  final List<String> paths;

  @override
  Future<List<String>> pickMediaFiles() async => paths;

  @override
  Future<String?> pickMediaFolder() async => null;
}

void _useLargeTestWindow(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('renders readiness-first Audilog shell and checks dependencies', (
    WidgetTester tester,
  ) async {
    _useLargeTestWindow(tester);

    await tester.pumpWidget(
      AudilogApp(
        bridgeClient: BridgeClient(
          connection: FakeBridgeConnection(
            readinessEvents: [
              BridgeEvent.fromJsonLine(
                '{"version":1,"event":"readiness.result","payload":{"ok":true,"checks":[{"key":"ffmpeg","label":"ffmpeg","ok":true,"severity":"required","message":"ffmpeg 사용 가능","hint":""},{"key":"whisper","label":"Whisper CLI","ok":true,"severity":"required","message":"Whisper CLI 사용 가능","hint":""}]}}',
              ),
            ],
            jobEvents: const [],
          ),
        ),
      ),
    );

    expect(find.text('첫 번째 전사를 준비합니다'), findsNothing);
    expect(
      find.text('Flutter 화면은 Python worker의 readiness/job 이벤트를 받아 표시합니다.'),
      findsNothing,
    );
    expect(find.text('준비 상태 확인'), findsOneWidget);

    await tester.tap(find.byKey(const Key('checkReadinessButton')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();

    expect(find.text('준비 완료'), findsWidgets);
    expect(find.text('ffmpeg 사용 가능'), findsOneWidget);
    expect(find.text('Whisper CLI 사용 가능'), findsOneWidget);
  });

  testWidgets(
    'renders selected media and completed output from controller state',
    (WidgetTester tester) async {
      _useLargeTestWindow(tester);

      final controller = AudilogController(
        client: BridgeClient(
          connection: FakeBridgeConnection(
            readinessEvents: const [],
            jobEvents: const [],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: AudilogHomePage(controller: controller)),
      );

      controller
        ..addMediaPath('/tmp/sample.m4a')
        ..statusMessage = '완료'
        ..outputFiles = const ['/tmp/out/sample/sample.txt']
        ..notifyListeners();
      await tester.pump();

      expect(find.text('/tmp/sample.m4a'), findsOneWidget);
      expect(find.text('완료'), findsWidgets);
      expect(find.text('/tmp/out/sample/sample.txt'), findsOneWidget);
    },
  );

  testWidgets(
    'renders TUI-equivalent processing controls and media picker actions',
    (WidgetTester tester) async {
      _useLargeTestWindow(tester);

      final controller = AudilogController(
        client: BridgeClient(
          connection: FakeBridgeConnection(
            readinessEvents: const [],
            jobEvents: const [],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AudilogHomePage(
            controller: controller,
            filePickerService: const _FakeFilePickerService([]),
          ),
        ),
      );

      expect(find.text('언어'), findsOneWidget);
      expect(find.text('작업'), findsOneWidget);
      expect(find.text('출력 형식'), findsOneWidget);
      expect(find.text('원본/추출 오디오 보관'), findsOneWidget);
      expect(find.text('화자 분리 사용'), findsNothing);
      controller.setEngine('whisperx');
      await tester.pump();
      expect(find.byKey(const Key('pickMediaButton')), findsOneWidget);
      expect(find.byKey(const Key('pickFolderButton')), findsOneWidget);

      await tester.tap(find.text('WhisperX 고급 설정'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('speakersField')), findsOneWidget);
      expect(find.byKey(const Key('whisperxModelField')), findsOneWidget);
      expect(find.byKey(const Key('whisperxBatchSizeField')), findsOneWidget);
    },
  );

  testWidgets(
    'enables start button after selecting media before readiness check',
    (WidgetTester tester) async {
      _useLargeTestWindow(tester);
      final temp = Directory.systemTemp.createTempSync('audilog_pick_');
      addTearDown(() => temp.delete(recursive: true));
      final media = File('${temp.path}/lesson.m4a')
        ..writeAsBytesSync([1, 2, 3]);
      final controller = AudilogController(
        client: BridgeClient(
          connection: FakeBridgeConnection(
            readinessEvents: [
              BridgeEvent.fromJsonLine(
                '{"version":1,"event":"readiness.result","payload":{"ok":true,"checks":[{"key":"ffmpeg","label":"ffmpeg","ok":true,"severity":"required","message":"ffmpeg 사용 가능","hint":""},{"key":"whisper","label":"Whisper","ok":true,"severity":"required","message":"Whisper 사용 가능","hint":""}]}}',
              ),
            ],
            jobEvents: const [],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: AudilogHomePage(
            controller: controller,
            filePickerService: _FakeFilePickerService([media.path]),
          ),
        ),
      );

      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('startJobButton')))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const Key('pickMediaButton')));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();

      expect(find.text(media.absolute.path), findsOneWidget);
      expect(controller.mediaPaths, contains(media.absolute.path));
      expect(controller.canStart, isTrue);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('startJobButton')))
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('renders progress percent and time estimate while running', (
    WidgetTester tester,
  ) async {
    _useLargeTestWindow(tester);
    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: const [],
          jobEvents: const [],
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: AudilogHomePage(controller: controller)),
    );

    controller
      ..isRunning = true
      ..statusMessage = 'WhisperX 전사/정렬 중...'
      ..jobEvents = const [
        JobEventPayload(
          kind: 'status',
          index: 1,
          total: 2,
          message: 'WhisperX 전사/정렬 중...',
          error: '',
          displayPath: 'first.m4a',
        ),
      ]
      ..notifyListeners();
    await tester.pump();

    expect(find.byKey(const Key('jobProgressBar')), findsOneWidget);
    expect(find.text('28%'), findsOneWidget);
    expect(find.textContaining('1/2'), findsOneWidget);
    expect(find.textContaining('first.m4a'), findsWidgets);
    expect(find.textContaining('WhisperX 전사/정렬 중...'), findsOneWidget);
  });

  testWidgets(
    'single-file running view avoids redundant count and duplicate stage text',
    (WidgetTester tester) async {
      _useLargeTestWindow(tester);
      final controller = AudilogController(
        client: BridgeClient(
          connection: FakeBridgeConnection(
            readinessEvents: const [],
            jobEvents: const [],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: AudilogHomePage(controller: controller)),
      );

      controller
        ..isRunning = true
        ..statusMessage = 'WhisperX 전사/정렬 중...'
        ..jobEvents = const [
          JobEventPayload(
            kind: 'status',
            index: 1,
            total: 1,
            message: 'WhisperX 전사/정렬 중...',
            error: '',
            displayPath: 'long.m4a',
          ),
        ]
        ..notifyListeners();
      await tester.pump();

      expect(find.textContaining('1/1'), findsNothing);
      expect(find.textContaining('WhisperX 전사/정렬 중...'), findsOneWidget);
    },
  );

  testWidgets('renders errors and output paths as selectable text', (
    WidgetTester tester,
  ) async {
    _useLargeTestWindow(tester);
    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: const [],
          jobEvents: const [],
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: AudilogHomePage(controller: controller)),
    );

    controller
      ..statusMessage = '작업 실패: traceback line 1\ntraceback line 2'
      ..readinessChecks = const [
        ReadinessCheckModel(
          key: 'whisper',
          label: 'Whisper',
          ok: false,
          severity: 'required',
          message: 'whisper command failed',
          hint: 'PATH를 확인하세요',
        ),
      ]
      ..jobEvents = const [
        JobEventPayload(
          kind: 'failed',
          index: 1,
          total: 1,
          message: '',
          error: 'ProcessException: detailed worker error',
          displayPath: 'sample.m4a',
          files: [],
        ),
      ]
      ..outputFiles = const ['/tmp/out/sample.txt']
      ..notifyListeners();
    await tester.pump();

    expect(
      find.widgetWithText(
        SelectableText,
        '작업 실패: traceback line 1\ntraceback line 2',
      ),
      findsWidgets,
    );
    expect(
      find.widgetWithText(
        SelectableText,
        'whisper command failed\nPATH를 확인하세요',
      ),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(
        SelectableText,
        'ProcessException: detailed worker error',
      ),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(SelectableText, '/tmp/out/sample.txt'),
      findsOneWidget,
    );
  });

  testWidgets('clears selected media from the media list', (
    WidgetTester tester,
  ) async {
    _useLargeTestWindow(tester);

    final controller = AudilogController(
      client: BridgeClient(
        connection: FakeBridgeConnection(
          readinessEvents: const [],
          jobEvents: const [],
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AudilogHomePage(
          controller: controller,
          filePickerService: const _FakeFilePickerService([]),
        ),
      ),
    );

    controller.addMediaPath('/tmp/lesson.mp4');
    await tester.pump();

    expect(find.text('/tmp/lesson.mp4'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clearMediaButton')));
    await tester.pump();

    expect(find.text('/tmp/lesson.mp4'), findsNothing);
    expect(find.text('아직 선택된 미디어가 없습니다.'), findsOneWidget);
  });
}
