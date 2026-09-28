class AudilogOptions {
  static const languages = <String>[
    'Korean',
    'English',
    'Japanese',
    'Chinese',
    'Spanish',
    'French',
    'German',
    'Italian',
    'Portuguese',
    'Russian',
    'Arabic',
    'Hindi',
  ];

  static const tasks = <String>['transcribe', 'translate'];
  static const outputFormats = <String>[
    'txt',
    'srt',
    'vtt',
    'tsv',
    'json',
    'all',
  ];
  static const engines = <String>['whisper', 'whisperx'];
}
