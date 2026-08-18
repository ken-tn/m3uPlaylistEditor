import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:m3u_playlist/models/audio_model.dart';
import 'package:m3u_playlist/models/playlist_model.dart';
import 'package:path/path.dart';
import 'package:path/path.dart' as path;
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util.dart';
import 'package:saf_util/saf_util_platform_interface.dart';

import 'log.dart';
import 'mp3_parser.dart';
import 'playlist_parser.dart';

const Map<String, Function> audioFileFormats = {'.mp3': toMP3};
// '.mp4',
// '.m4a',
// '.m4b',
// '.aac',
// '.flac',
// '.ogg',
// '.wav',
// '.opus',

final _safUtilPlugin = SafUtil();
final _safStreamPlugin = SafStream();

Future<void> _requestPermissions() async {
  if (Platform.isAndroid) {
    var androidInfo = await DeviceInfoPlugin().androidInfo;
    final int sdkInt = androidInfo.version.sdkInt;
    if (sdkInt <= 29) {
      // await [
      //   Permission.storage,
      // ].request();
    } else if (sdkInt >= 30) {
      // await [
      //   Permission.manageExternalStorage,
      // ].request();
    }

    return;
  }

  if (Platform.isIOS) {
    // var iosInfo = await DeviceInfoPlugin().iosInfo;
    // var systemName = iosInfo.systemName;
    // var version = iosInfo.systemVersion;
    // var name = iosInfo.name;
    // var model = iosInfo.model;
    // print('$systemName $version, $name $model');
    // iOS 13.1, iPhone 11 Pro Max iPhone

    return;
  }
}

Future<String> getPlaylistsUri() async {
  final bool grantedMusic = await _safUtilPlugin.hasPersistedPermission(
    'content://com.android.externalstorage.documents/document/primary%3AMusic',
    checkWrite: true,
  );
  logger.d("Music directory permissions: $grantedMusic");
  // This is a first launch
  // App uses permissions to track playlist directories
  if (!grantedMusic) {
    await waitSafPermission(
      'content://com.android.externalstorage.documents/document/primary%3APlaylists',
    );
    logger.d("Waiting for Music directory permissions...");
  }

  final bool grantedPlaylist = await _safUtilPlugin.hasPersistedPermission(
    'content://com.android.externalstorage.documents/document/primary%3APlaylists',
    checkWrite: true,
  );
  logger.d("Top-level directory permissions: $grantedPlaylist");
  if (!grantedPlaylist) {
    // Default to playlists on documents directory
    // If there's no folder the user decide
    late String chosenUri;
    Directory storageDirectory = Directory('/storage/emulated/0/');
    Directory playlists = Directory('${storageDirectory.path}/Playlists');

    // exists on uri doesn't work, but this does
    if (playlists.existsSync()) {
      logger.d('Documents Playlists found');

      chosenUri = await waitSafPermission(
        'content://com.android.externalstorage.documents/document/primary%3APlaylists',
      );
    } else {
      // We can write in the documents directory without extra permissions
      Directory documentsPlaylist = Directory(
        '${storageDirectory.path}/Documents/Playlists',
      );
      if (!documentsPlaylist.existsSync()) {
        logger.d('Playlists not found, created directory.');
        documentsPlaylist.createSync();
      } else {
        logger.d('Documents Playlists directory found');
      }

      chosenUri = await waitSafPermission(
        'content://com.android.externalstorage.documents/document/primary%3ADocuments%2FPlaylists',
      );
    }

    logger.d("Chosen URI: $chosenUri");
  }

  // TODO: support more than 1 music path
  return 'content://com.android.externalstorage.documents/tree/primary%3ADocuments%2FPlaylists';
}

Future<Object?> createPlaylistFile(String name) async {
  //await _requestPermissions();
  final String playlistUri = await getPlaylistsUri();

  // TODO: fix this
  // const List<DocumentFileColumn> columns = <DocumentFileColumn>[
  //   DocumentFileColumn.displayName,
  // ];

  final List<SafDocumentFile> files = await _safUtilPlugin.list(playlistUri);

  for (SafDocumentFile file in files) {
    if (basenameWithoutExtension(file.name) == name) {
      return file;
    }
  }

  Uint8List empty = Uint8List(0);
  return await _safStreamPlugin.writeFileBytes(
    playlistUri,
    '$name.m3u',
    'audio/x-mpegurl',
    empty,
  );
}

List<FileSystemEntity> ignoredListSync(
  Directory currentDir, [
  List<FileSystemEntity>? foundFiles,
]) {
  List<FileSystemEntity> files = currentDir.listSync(followLinks: false);
  if (files.isEmpty) {
    return files;
  }

  // solves concurrency error
  List<FileSystemEntity> subFiles = [];
  for (FileSystemEntity dir in files) {
    // android 11: /Android/ access not allowed
    if (dir is Directory && !dir.path.toLowerCase().contains('android')) {
      subFiles.addAll(ignoredListSync(dir, foundFiles));
    }
  }

  files.addAll(subFiles);

  return files;
}

Future<String> waitSafPermission(String uri) async {
  final hasPersistPermission = await _safUtilPlugin.hasPersistedPermission(uri, checkWrite: true);
  if (hasPersistPermission) {
    return uri;
  }

  bool hasPermission = false;
  while (!hasPermission) {
    SafDocumentFile? file = await _safUtilPlugin.pickDirectory(
      initialUri: uri,
      writePermission: true,
      persistablePermission: true,
    );
    if (file != null) {
      hasPermission = true;
    }
  }

  return uri;
}

/// Convert a [uriPath] to a SD path
String toRealPath(String uriPath) {
  String sdPath = Uri.decodeFull(basename(uriPath));
  sdPath = sdPath.substring(sdPath.indexOf(':') + 1);

  return '/storage/emulated/0/$sdPath';
}

/// Convert a [sdPath] to a Uri path
String toUriPath(String sdPath) {
  // Remove sdcard prefix
  String uriPath = sdPath.replaceFirst(RegExp(r'/storage/emulated/0/'), '');
  // Get top-level directory name
  String dirName = uriPath.substring(0, uriPath.indexOf("/"));
  // Uri encode path
  uriPath = Uri.encodeComponent(uriPath);
  // Prefix with Uri location
  uriPath = 'content://com.android.externalstorage.documents/tree/primary%3A$dirName/document/primary%3A$uriPath';

  return uriPath;
}

Future<List<SafDocumentFile>> recursiveListFiles(String directoryUri) async {
  logger.d("Recursively scanning $directoryUri");
  if (directoryUri.contains('.thumbnails')) {
    logger.d('Not scanning, contains .thumbnails $directoryUri.');
    return [];
  }

  // seems to error
  // bool hasPermission = await _safUtilPlugin.hasPersistedPermission(directoryUri);
  // if (!hasPermission) {
  //   logger.d('Failed to read $directoryUri.');
  //   return [];
  // }

  List<SafDocumentFile> unfilteredFiles = await _safUtilPlugin.list(
    directoryUri,
  );

  List<SafDocumentFile> files = [];
  for (SafDocumentFile file in unfilteredFiles) {
    logger.d('Found ${file.name}.');
    if (file.isDir) {
      files.addAll(await recursiveListFiles(file.uri));
      // TODO: improve this check for audio files
    } else if (file.name.contains('.mp3') || file.name.contains('.m3u') || file.name.contains('.m3u8')) {
      files = [...files, file];
    }
  }

  return files;
}

Future? isLoading;
Future<List<Playlist>> loadPlaylists() async {
  if (isLoading != null) {
    await isLoading;
  }
  final Completer completer = Completer<bool>();
  isLoading = completer.future;
  List<Playlist> playlists = [];

  if (Platform.isAndroid) {
    final String playlistUri = await getPlaylistsUri();

    logger.d("Asynchronously loading playlists from $playlistUri");
    List<SafDocumentFile> playlistFiles = await recursiveListFiles(playlistUri);
    logger.d("Playlists ${playlistFiles.length}");
    for (SafDocumentFile entity in playlistFiles) {
      // TODO: improve this check for audio files
      if (entity.name.contains('.m3u') || entity.name.contains('.m3u8')) {
        playlists.add(await toPlaylist(entity));
      }
    }
  }

  completer.complete(true);
  logger.d("Parsed all playlists");
  return playlists;
}

Future<List<Audio>> loadAudio() async {
  if (isLoading != null) {
    await isLoading;
  }
  final Completer completer = Completer<bool>();
  isLoading = completer.future;
  //await _requestPermissions();

  List<Audio> songs = [];
  List<Future<Audio>> parsingSongs = [];
  if (Platform.isAndroid) {
    int processing = 0;
    int batchSize = 20;
    logger.d("Asynchronously loading audio.");
    List<SafDocumentFile> audioFiles = await recursiveListFiles('content://com.android.externalstorage.documents/tree/primary%3AMusic');
    for (SafDocumentFile entity in audioFiles) {
      for (var entry in audioFileFormats.entries) {
        if (path.extension(entity.name) == entry.key) {
          // process in batches of batchSize
          if (processing > batchSize) {
            await Future.wait(parsingSongs).then(
              (loadedAudios) => {
                songs.addAll(loadedAudios),
                parsingSongs = [],
                processing = 0,
              },
            );
          }
          processing++;
          Future<Audio> parsedAudio = entry.value(entity);
          parsingSongs.add(parsedAudio);
        }
      }
    }
  }

  // wait for the last futures to finish
  await Future.wait(parsingSongs)
      .then((loadedAudios) => {songs.addAll(loadedAudios)});
  completer.complete(true);
  logger.d("Parsed all audio, found ${songs.length}");
  return songs;
}
