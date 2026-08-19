import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/media_information.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:m3u_playlist/models/audio_model.dart';
import 'package:m3u_playlist/utilities/sql_utils.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util_platform_interface.dart';
import 'package:uuid/uuid.dart';

import 'log.dart';

final _safStreamPlugin = SafStream();
const uuid = Uuid();

Future<Audio> parseAudioFile(SafDocumentFile file) async {
  final uri = file.uri;
  final lastModified = file.lastModified;

  logger.i('Parsing audio: $uri\nFile last modified $lastModified');

  // ---------------------------------------------------------------------------
  // Database cache
  // ---------------------------------------------------------------------------

  final results = await findAudio(uri);

  if (results.isNotEmpty) {
    final entry = results.first.row;

    final cachedLastModified = _parseInt(entry[2]);

    if (cachedLastModified != null && cachedLastModified == lastModified) {
      logger.d('Loading cached database entry for $uri');

      return Audio(
        path: entry[0] as String,
        fileType: entry[1] as String,
        lastModified: cachedLastModified,
        tags: _decodeTags(entry[3]),
      );
    }

    logger.d(
      'Cached entry is stale for $uri '
      '(cached=$cachedLastModified, current=$lastModified)',
    );
  }

  // ---------------------------------------------------------------------------
  // Temporary files
  // ---------------------------------------------------------------------------

  final tempDirectory = await getTemporaryDirectory();
  final supportDirectory = await getApplicationSupportDirectory();

  final id = uuid.v4();

  final audioPath = join(tempDirectory.path, id);
  final coverPath = join(supportDirectory.path, '$id.jpg');

  final audioFile = File(audioPath);
  final coverFile = File(coverPath);

  bool coverOwnedByAudio = false;

  try {
    // -------------------------------------------------------------------------
    // Copy SAF file locally
    // -------------------------------------------------------------------------

    logger.d('Copying SAF file to $audioPath');

    await _safStreamPlugin.copyToLocalFile(uri, audioPath);

    if (!await audioFile.exists()) {
      throw StateError('SAF copy did not produce a local file: $audioPath');
    }

    // -------------------------------------------------------------------------
    // Probe metadata
    // -------------------------------------------------------------------------

    final probeSession = await FFprobeKit.getMediaInformation(audioPath);

    final information = probeSession.getMediaInformation();

    if (information == null) {
      final returnCode = await probeSession.getReturnCode();
      final failStackTrace = await probeSession.getFailStackTrace();

      logger.e(
        'FFprobe failed for $uri',
        error: '$returnCode\n$failStackTrace',
      );

      throw FormatException('Unable to parse audio: $uri');
    }

    // -------------------------------------------------------------------------
    // Construct Audio
    // -------------------------------------------------------------------------

    final tags = <String, dynamic>{};

    final format = information.getFormatProperties();

    if (format != null) {
      final rawTags = format['tags'];

      if (rawTags is Map) {
        _addTags(tags, rawTags);
      }
    }

    // Check stream-level tags as well.
    if (tags.isEmpty) {
      final streams = information.getStreams();

      for (final stream in streams) {
        final properties = stream.getAllProperties();

        if (properties != null) {
          final rawTags = properties['tags'];

          if (rawTags is Map) {
            _addTags(tags, rawTags);
          }
        }
      }
    }

    // -------------------------------------------------------------------------
    // Extract embedded cover
    // -------------------------------------------------------------------------

    final hasCover = _hasAttachedPicture(information);
    if (hasCover) {
      await _extractCover(inputPath: audioPath, outputPath: coverPath);
    }

    if (hasCover) {
      tags['cover'] = coverPath;
      coverOwnedByAudio = true;

      logger.d('Set cover for $uri');
    }

    logger.d('Parsed tags for $uri: $tags');

    final fileType = extension(file.name).toLowerCase();
    final audio = Audio(
      path: uri,
      fileType: fileType,
      lastModified: lastModified,
      tags: tags,
    );

    // -------------------------------------------------------------------------
    // Save cache
    // -------------------------------------------------------------------------

    await insertAudio(audio);

    return audio;
  } finally {
    // The local MP3 is always temporary.
    await _deleteIfExists(audioFile);

    if (!coverOwnedByAudio) {
      await _deleteIfExists(coverFile);
    }
  }
}

bool _hasAttachedPicture(MediaInformation information) {
  final streams = information.getStreams();

  for (final stream in streams) {
    final properties = stream.getAllProperties();

    if (properties?['disposition']?['attached_pic'] == 1) {
      return true;
    }
  }

  return false;
}

Future<bool> _extractCover({
  required String inputPath,
  required String outputPath,
}) async {
  try {
    final session = await FFmpegKit.execute(
      '-y '
      '-i "${_escapeShellArgument(inputPath)}" '
      '-map 0:v:0 '
      '-frames:v 1 '
      '-c:v mjpeg '
      '-q:v 2 '
      '"${_escapeShellArgument(outputPath)}"',
    );

    final returnCode = await session.getReturnCode();

    if (!ReturnCode.isSuccess(returnCode)) {
      final output = await session.getOutput();
      final failStackTrace = await session.getFailStackTrace();

      logger.w(
        'Failed to extract audio cover.\n'
        'Return code: $returnCode\n'
        'Output: $output\n'
        'Stack trace: $failStackTrace',
      );

      return false;
    }

    final coverFile = File(outputPath);

    if (!await coverFile.exists()) {
      logger.w('FFmpeg succeeded but produced no cover: $outputPath');
      return false;
    }

    return true;
  } catch (e, stackTrace) {
    logger.w(
      'Exception while extracting audio cover',
      error: '$e\n$stackTrace',
    );

    return false;
  }
}

void _addTags(Map<String, dynamic> destination, Map<dynamic, dynamic> source) {
  for (final entry in source.entries) {
    if (entry.key != null && entry.value != null) {
      destination[entry.key.toString().toLowerCase()] = entry.value;
    }
  }
}

Map<String, dynamic> _decodeTags(dynamic value) {
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }

  if (value is String && value.isNotEmpty) {
    try {
      final decoded = json.decode(value);

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (e) {
      logger.w('Failed to decode cached MP3 tags: $e');
    }
  }

  return <String, dynamic>{};
}

int? _parseInt(dynamic value) {
  if (value is int) {
    return value;
  }

  return int.tryParse(value?.toString() ?? '');
}

Future<void> _deleteIfExists(File file) async {
  try {
    if (await file.exists()) {
      await file.delete();
    }
  } catch (e) {
    logger.w('Failed to delete temporary file ${file.path}: $e');
  }
}

/// FFmpegKit receives a command string rather than an argument list, so escape
/// paths before inserting them into the command.
String _escapeShellArgument(String value) {
  return value.replaceAll('"', r'\"');
}
