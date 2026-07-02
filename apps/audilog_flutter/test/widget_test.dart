import 'package:audilog_flutter/bridge_client.dart';
import 'package:audilog_flutter/bridge_event.dart';
import 'package:audilog_flutter/main.dart';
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
  Stream<BridgeEvent> send(BridgeCommandRequest request) async* {
    final events = request.command == 'readiness.check'
        ? readinessEvents
        : jobEvents;
    for (final event in events) {
      yield event;
    }
  }
}

void main() {
  testWidgets('renders readiness-first Audilog shell and checks dependencies', (
    WidgetTester tester,
  ) async {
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

    expect(find.text('첫 번째 전사를 준비합니다'), findsOneWidget);
    expect(find.text('준비 상태 확인'), findsOneWidget);

    await tester.tap(find.byKey(const Key('checkReadinessButton')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();

    expect(find.text('준비 완료'), findsOneWidget);
    expect(find.text('ffmpeg 사용 가능'), findsOneWidget);
    expect(find.text('Whisper CLI 사용 가능'), findsOneWidget);
  });

  testWidgets('adds media path and displays completed output from worker events', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      AudilogApp(
        bridgeClient: BridgeClient(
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
      ),
    );

    await tester.tap(find.byKey(const Key('checkReadinessButton')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();

    await tester.enterText(
      find.byKey(const Key('mediaPathField')),
      '/tmp/sample.m4a',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(find.text('/tmp/sample.m4a'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('startJobButton')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('startJobButton')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();

    expect(find.text('완료'), findsWidgets);
    expect(find.text('/tmp/out/sample/sample.txt'), findsOneWidget);
  });
}
