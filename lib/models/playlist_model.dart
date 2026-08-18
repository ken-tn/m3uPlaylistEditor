import 'dart:convert';

import 'package:m3u_playlist/models/audio_model.dart';
import 'package:m3u_playlist/utilities/sql_utils.dart';
import 'package:path/path.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_stream/saf_stream_platform_interface.dart';
import 'package:saf_util/saf_util.dart';

import '../utilities/file_utils.dart';
import '../utilities/log.dart';

class Playlist {
  final _safStreamPlugin = SafStream();
  final _safUtilPlugin = SafUtil();
  final String path;
  List<String> songs;
  final List<List<String>> past = [];
  final List<List<String>> future = [];

  Playlist({
    required this.path,
    required this.songs,
  });

  // Convert a PlaylistFile into a Map. The keys must correspond to the names of the
  // columns in the database.
  Map<String, dynamic> toMap() {
    return {
      'path': path,
    };
  }

  List<Audio> toList(List<Audio> loadedSongs) {
    List<Audio> mapped = [];

    for (String path in songs) {
      bool found = false;
      for (Audio loadedAudio in loadedSongs) {
        if (path == loadedAudio.path) {
          found = true;
          mapped.add(loadedAudio);

          break;
        }
      }

      if (!found) {
        // no audio found, add null entry
        mapped.add(Audio(
          path: path,
          fileType: extension(path),
          lastModified: 0,
          tags: {'isMissing': true},
        ));
      }
    }

    return mapped;
  }

  bool redo() {
    if (future.isEmpty) {
      logger.d("Redo failed");
      return false;
    }

    List<String> next = future.removeAt(0);
    past.add(List<String>.from(songs));
    songs = next;

    return true;
  }

  bool undo() {
    if (past.isEmpty) {
      logger.d("Undo failed");
      return false;
    }

    List<String> prev = past.removeLast();
    future.insert(0, List<String>.from(songs));
    songs = prev;

    return true;
  }

  void addMove() {
    past.add(List<String>.from(songs));
    future.clear();
  }

  bool add(String path) {
    for (String song in songs) {
      if (song == path) {
        return false;
      }
    }

    addMove();
    songs.add(path);
    return true;
  }

  bool remove(String path) {
    for (String song in songs) {
      if (song == path) {
        addMove();
        songs.remove(song);
        return true;
      }
    }

    return false;
  }

  bool swap(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) {
      // removing the item at oldIndex will shorten the list by 1.
      newIndex -= 1;
    }

    if ((oldIndex < 0 || oldIndex > songs.length - 1) ||
        (newIndex < 0 || newIndex > songs.length - 1)) {
      logger.d('Playlist failed to move: $oldIndex to $newIndex.');
      return false;
    }
    addMove();
    logger.d('Playlist moving $oldIndex to $newIndex');

    final String old = songs[oldIndex];
    if (oldIndex < newIndex) {
      // shift everything back
      for (var i = oldIndex; i < newIndex; i++) {
        songs[i] = songs[i + 1];
      }

      songs[newIndex] = old;
    } else {
      // shift everything forward
      for (var i = oldIndex; i > newIndex; i--) {
        songs[i] = songs[i - 1];
      }

      songs[newIndex] = old;
    }

    return true;
  }

  String name() {
    return basenameWithoutExtension(Uri.decodeFull(path));
  }

  Future<bool?> delete() async {
    logger.i("Deleting playlist $path");
    List<int> fileBytes = await _safStreamPlugin.readFileBytes(path);

    // Failed to get playlist content, abort
    // if (fileBytes == null) {
    //   return null;
    // }

    // Don't save an empty playlist
    if (fileBytes.isEmpty) {
      await _safUtilPlugin.delete(path, false);
      return true;
    }

    await _safUtilPlugin.delete(path, false);
    // Backup playlist in database
    insertDeleted(name(), fileBytes.toString());

    return true;
  }

  Future<SafNewFile> save() async {
    logger.d("Attempting to save.");

    String output = '';
    for (String song in songs) {
      output += '${toRealPath(song)}\n';
    }

    // remove file endline
    output = output.substring(0, output.length - 1);
    logger.d('Saving playlist\n$output');

    return await _safStreamPlugin.writeFileUriBytes(
      path,
      utf8.encode(output),
    );
  }

  @override
  String toString() {
    return 'Playlist{path: $path, songs: ${songs.length}}';
  }
}
