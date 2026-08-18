import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:m3u_playlist/models/playlist_model.dart';
import 'package:m3u_playlist/utilities/sql_utils.dart';
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_util/saf_util_platform_interface.dart';
import 'file_utils.dart';
import 'log.dart';

final _safStreamPlugin = SafStream();

Future<Playlist> toPlaylist(SafDocumentFile file) async {
  List<String> songs = [];

  logger.d("Reading playlist ${file.uri}");
  Uint8List content = await _safStreamPlugin.readFileBytes(file.uri);
  if (content.isEmpty) {
    logger.d("Empty playlist found ${file.uri}");
    return Playlist(path: file.uri, songs: []);
  }

  const splitter = LineSplitter();
  splitter
      .convert(utf8.decode(content))
      .forEach((line) {
        songs.add(toUriPath(line));
        logger.d("Adding song to playlist ${toUriPath(line)}");
      }
  );

  Playlist newPlaylist = Playlist(path: file.uri, songs: songs);
  insertPlaylist(newPlaylist);

  logger.d("Playlist found ${file.uri}");
  return newPlaylist;
}
