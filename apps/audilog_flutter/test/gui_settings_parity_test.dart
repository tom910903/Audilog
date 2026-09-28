import 'package:audilog_flutter/audilog_controller.dart';
import 'package:audilog_flutter/bridge_client.dart';
import 'package:audilog_flutter/bridge_event.dart';
import 'package:flutter_test/flutter_test.dart';

class RecordingBridgeConnection implements BridgeConnection {
  final requests = <BridgeCommandRequest>[];

  @override
  Stream<BridgeEvent> send(BridgeCommandRequest request) async* {
    requests.add(request);
    if (request.command == 'readiness.check') {
      yield BridgeEvent.fromJsonLine(
        '{"version":1,"event":"readiness.result","payload":{"ok":true,"checks":[]}}',
      );
      return;
    }
    yield BridgeEvent.fromJsonLine(
      '{"version":1,"event":"job.started","payload":{"kind":"started","index":1,"total":1,"message":"처리 시작","error":"","job":{"display_path":"sample.m4a","media_path":"/tmp/sample.m4a","root":"/tmp"}}}',
    );
  }
}

void main() {
  test(
    'controller sends TUI-equivalent processing settings to bridge worker',
    () async {
      final connection = RecordingBridgeConnection();
      final controller = AudilogController(
        client: BridgeClient(connection: connection),
      );

      controller
        ..setEngine('whisperx')
        ..setLanguage('English')
        ..setTask('translate')
        ..setOutputFormat('all')
        ..setKeepAudio(true)
        ..setDiarize(true)
        ..setSpeakers('2')
        ..setWhisperxModel('large-v2')
        ..setWhisperxDevice('cpu')
        ..setWhisperxComputeType('int8')
        ..setWhisperxBatchSize('8')
        ..setOutputDir('/tmp/out')
        ..addMediaPath('/tmp/sample.m4a');

      await controller.checkReadiness();
      await controller.startJob();

      final jobRequest = connection.requests.singleWhere(
        (request) => request.command == 'job.start',
      );
      expect(jobRequest.payload, containsPair('engine', 'whisperx'));
      expect(jobRequest.payload, containsPair('language', 'English'));
      expect(jobRequest.payload, containsPair('task', 'translate'));
      expect(jobRequest.payload, containsPair('output_format', 'all'));
      expect(jobRequest.payload, containsPair('keep_audio', true));
      expect(jobRequest.payload, containsPair('diarize', true));
      expect(jobRequest.payload, containsPair('speakers', '2'));
      expect(jobRequest.payload, containsPair('whisperx_model', 'large-v2'));
      expect(jobRequest.payload, containsPair('whisperx_device', 'cpu'));
      expect(jobRequest.payload, containsPair('whisperx_compute_type', 'int8'));
      expect(jobRequest.payload, containsPair('whisperx_batch_size', 8));
    },
  );

  test('invalid WhisperX batch size is not sent as a number', () async {
    final connection = RecordingBridgeConnection();
    final controller = AudilogController(
      client: BridgeClient(connection: connection),
    );

    controller
      ..setWhisperxBatchSize('not-a-number')
      ..addMediaPath('/tmp/sample.m4a');
    await controller.checkReadiness();
    await controller.startJob();

    final jobRequest = connection.requests.singleWhere(
      (request) => request.command == 'job.start',
    );
    expect(jobRequest.payload.containsKey('whisperx_batch_size'), isFalse);
    expect(controller.statusMessage, '처리 시작');
  });
}
