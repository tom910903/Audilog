import 'dart:convert';

class BridgeEvent {
  const BridgeEvent({
    required this.version,
    required this.event,
    required this.payload,
    this.id,
  });

  final int version;
  final String event;
  final String? id;
  final Map<String, Object?> payload;

  factory BridgeEvent.fromJsonLine(String line) {
    final decoded = jsonDecode(line);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Bridge event must be a JSON object');
    }
    final version = decoded['version'];
    final event = decoded['event'];
    final payload = decoded['payload'];
    final id = decoded['id'];
    if (version is! int) {
      throw const FormatException('Bridge event version must be an int');
    }
    if (event is! String || event.isEmpty) {
      throw const FormatException(
        'Bridge event name must be a non-empty string',
      );
    }
    if (payload is! Map<String, Object?>) {
      throw const FormatException('Bridge event payload must be an object');
    }
    if (id != null && id is! String) {
      throw const FormatException(
        'Bridge event id must be a string when present',
      );
    }
    return BridgeEvent(
      version: version,
      event: event,
      id: id as String?,
      payload: payload,
    );
  }

  bool get isJobEvent => event.startsWith('job.');
}

class JobEventPayload {
  const JobEventPayload({
    required this.kind,
    required this.index,
    required this.total,
    required this.message,
    required this.error,
    this.displayPath,
    this.outputDir,
    this.files = const <String>[],
  });

  final String kind;
  final int index;
  final int total;
  final String message;
  final String error;
  final String? displayPath;
  final String? outputDir;
  final List<String> files;

  factory JobEventPayload.fromBridgeEvent(BridgeEvent event) {
    final payload = event.payload;
    final kind = payload['kind'];
    final index = payload['index'];
    final total = payload['total'];
    final message = payload['message'];
    final error = payload['error'];
    if (kind is! String ||
        index is! int ||
        total is! int ||
        message is! String ||
        error is! String) {
      throw const FormatException('Invalid job event payload');
    }

    String? displayPath;
    final job = payload['job'];
    if (job is Map<String, Object?>) {
      final rawDisplayPath = job['display_path'];
      if (rawDisplayPath is String) {
        displayPath = rawDisplayPath;
      }
    }

    String? outputDir;
    var files = const <String>[];
    final result = payload['result'];
    if (result is Map<String, Object?>) {
      final rawOutputDir = result['output_dir'];
      if (rawOutputDir is String) {
        outputDir = rawOutputDir;
      }
      final rawFiles = result['files'];
      if (rawFiles is List) {
        files = rawFiles.whereType<String>().toList(growable: false);
      }
    }

    return JobEventPayload(
      kind: kind,
      index: index,
      total: total,
      message: message,
      error: error,
      displayPath: displayPath,
      outputDir: outputDir,
      files: files,
    );
  }
}
