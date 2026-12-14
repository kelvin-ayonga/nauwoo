import 'dart:io';

import 'package:http/http.dart' as http;

/// Lets the manager stop a transfer without throwing away what arrived.
class DownloadControl {
  bool _stopped = false;
  bool get isStopped => _stopped;
  void stop() => _stopped = true;
}

class DownloadException implements Exception {
  DownloadException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Fetches one file into a `.part` file, continuing from whatever is already
/// there. Injectable so tests need no network.
abstract class ModelDownloader {
  /// Appends to [part] until it holds [expectedBytes] or [control] stops.
  /// [onBytes] reports the size of [part] after each chunk.
  Future<void> fetch(
    Uri url,
    File part, {
    required int expectedBytes,
    required void Function(int bytesOnDisk) onBytes,
    required DownloadControl control,
  });
}

/// A resumable download over HTTP `Range`. When the server ignores the range
/// (answers 200, not 206) the partial file is restarted so it is never
/// corrupted by a doubled prefix.
class HttpModelDownloader implements ModelDownloader {
  HttpModelDownloader({http.Client? client}) : _http = client ?? http.Client();
  final http.Client _http;

  @override
  Future<void> fetch(
    Uri url,
    File part, {
    required int expectedBytes,
    required void Function(int bytesOnDisk) onBytes,
    required DownloadControl control,
  }) async {
    await part.parent.create(recursive: true);
    var have = await part.exists() ? await part.length() : 0;
    if (have > expectedBytes) {
      await part.delete();
      have = 0;
    }
    if (have == expectedBytes) {
      onBytes(have);
      return;
    }
    final req = http.Request('GET', url);
    if (have > 0) req.headers['range'] = 'bytes=$have-';
    final http.StreamedResponse res;
    try {
      res = await _http.send(req);
    } on SocketException catch (e) {
      throw DownloadException('No connection (${e.message}).');
    } on http.ClientException catch (e) {
      throw DownloadException('Could not reach the server (${e.message}).');
    }
    if (res.statusCode == 416) {
      // Our offset is past the end: the file on disk is wrong. Start again.
      await part.delete();
      throw DownloadException('The partial download was invalid. Try again.');
    }
    if (res.statusCode != 200 && res.statusCode != 206) {
      throw DownloadException('The server answered ${res.statusCode}.');
    }
    final resumed = res.statusCode == 206 && have > 0;
    if (!resumed) have = 0;
    final sink = part.openWrite(
      mode: resumed ? FileMode.append : FileMode.write,
    );
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        have += chunk.length;
        onBytes(have);
        if (control.isStopped) break;
      }
    } on http.ClientException catch (e) {
      throw DownloadException('The connection dropped (${e.message}).');
    } on SocketException catch (e) {
      throw DownloadException('The connection dropped (${e.message}).');
    } finally {
      await sink.flush();
      await sink.close();
    }
  }
}
