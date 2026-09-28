import 'dart:io';

class MediaDiscovery {
  static const videoExtensions = <String>{
    '.mp4',
    '.mkv',
    '.mov',
    '.avi',
    '.wmv',
    '.flv',
    '.webm',
    '.m4v',
    '.mts',
    '.ts',
  };

  static const audioExtensions = <String>{
    '.mp3',
    '.wav',
    '.m4a',
    '.aac',
    '.flac',
    '.ogg',
    '.opus',
    '.wma',
    '.aiff',
    '.aif',
    '.caf',
  };

  static const mediaExtensions = <String>{
    ...videoExtensions,
    ...audioExtensions,
  };

  static Future<List<String>> discover(List<String> paths) async {
    final media = <String>{};
    for (final rawPath in paths) {
      final trimmed = rawPath.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final type = await FileSystemEntity.type(trimmed, followLinks: false);
      if (type == FileSystemEntityType.file && _isSupportedMedia(trimmed)) {
        media.add(File(trimmed).absolute.path);
      } else if (type == FileSystemEntityType.directory) {
        await for (final entity in Directory(
          trimmed,
        ).list(recursive: true, followLinks: false)) {
          if (entity is File && _isSupportedMedia(entity.path)) {
            media.add(entity.absolute.path);
          }
        }
      }
    }
    final sorted = media.toList(
      growable: false,
    )..sort((left, right) => left.toLowerCase().compareTo(right.toLowerCase()));
    return sorted;
  }

  static bool _isSupportedMedia(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) {
      return false;
    }
    return mediaExtensions.contains(path.substring(dot).toLowerCase());
  }
}
