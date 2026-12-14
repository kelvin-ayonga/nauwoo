import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/article.dart';

/// Limits for pictures saved with an article.
class ImageLimits {
  const ImageLimits({
    this.maxImages = 30,
    this.maxImageBytes = 3 * 1024 * 1024,
    this.maxTotalBytes = 15 * 1024 * 1024,
    this.minImageBytes = 1024,
    this.timeout = const Duration(seconds: 12),
    this.maxRedirects = 4,
    this.parallel = 4,
    this.totalTime = const Duration(seconds: 25),
  });
  final int maxImages, maxImageBytes, maxTotalBytes, minImageBytes;
  final Duration timeout;

  /// After this long no new pictures are started.
  final Duration totalTime;
  final int maxRedirects, parallel;
}

/// False for addresses that point inside the device's own network: loopback,
/// private ranges, link-local, and names with no public domain. An article's
/// pictures must never make the app call such a host.
bool isPublicWebUrl(Uri u) {
  if (u.scheme != 'http' && u.scheme != 'https') return false;
  final host = u.host.toLowerCase();
  if (host.isEmpty) return false;
  final ip = InternetAddress.tryParse(host);
  if (ip != null) return _isPublicIp(ip);
  if (!host.contains('.')) return false;
  return !(host == 'localhost' ||
      host.endsWith('.localhost') ||
      host.endsWith('.local') ||
      host.endsWith('.internal') ||
      host.endsWith('.lan') ||
      host.endsWith('.home.arpa'));
}

bool _isPublicIp(InternetAddress ip) {
  final b = ip.rawAddress;
  if (ip.type == InternetAddressType.IPv4) {
    final a = b[0], c = b[1];
    if (a == 0 || a == 10 || a == 127) return false;
    if (a == 169 && c == 254) return false;
    if (a == 172 && c >= 16 && c <= 31) return false;
    if (a == 192 && c == 168) return false;
    if (a == 100 && c >= 64 && c <= 127) return false;
    if (a >= 224) return false;
    return true;
  }
  if (b.length != 16) return false;
  // ::, ::1 and IPv4-mapped addresses (checked as the IPv4 inside).
  final allZeroHead = b.sublist(0, 10).every((x) => x == 0);
  if (allZeroHead && b[10] == 0xff && b[11] == 0xff) {
    return _isPublicIp(
      InternetAddress.fromRawAddress(Uint8List.fromList(b.sublist(12))),
    );
  }
  if (b.sublist(0, 15).every((x) => x == 0)) return false;
  if ((b[0] & 0xfe) == 0xfc) return false; // fc00::/7 unique local
  if (b[0] == 0xfe && (b[1] & 0xc0) == 0x80) return false; // fe80::/10
  if (b[0] == 0xff) return false;
  return true;
}

/// The file extension for picture bytes, from their first bytes; null when
/// they are not a picture type the app can show.
String? sniffImageExtension(Uint8List b) {
  bool starts(List<int> m, [int at = 0]) {
    if (b.length < at + m.length) return false;
    for (var i = 0; i < m.length; i++) {
      if (b[at + i] != m[i]) return false;
    }
    return true;
  }

  if (starts([0x89, 0x50, 0x4e, 0x47])) return '.png';
  if (starts([0xff, 0xd8, 0xff])) return '.jpg';
  if (starts([0x47, 0x49, 0x46, 0x38])) return '.gif';
  if (starts([0x52, 0x49, 0x46, 0x46]) && starts([0x57, 0x45, 0x42, 0x50], 8)) {
    return '.webp';
  }
  if (starts([0x42, 0x4d])) return '.bmp';
  return null;
}

/// Downloads the pictures at [urls], skipping any that fail: wrong type, too
/// big, too small (tracking pixels), unreachable, or on a private host. Works
/// in batches, in order, and stops at the count and total-size limits. The
/// result maps each address that worked to its bytes.
Future<Map<String, CapturedImage>> downloadArticleImages(
  List<String> urls,
  http.Client client, {
  ImageLimits limits = const ImageLimits(),
  Map<String, String> headers = const {},
}) async {
  final out = <String, CapturedImage>{};
  var total = 0;
  final queue = urls.toSet().toList();
  final clock = Stopwatch()..start();
  for (var i = 0; i < queue.length; i += limits.parallel) {
    if (out.length >= limits.maxImages || clock.elapsed > limits.totalTime) {
      break;
    }
    final batch = queue.skip(i).take(limits.parallel).toList();
    final got = await Future.wait([
      for (final u in batch) _fetchOne(u, client, limits, headers),
    ]);
    for (var k = 0; k < batch.length; k++) {
      final img = got[k];
      if (img == null) continue;
      if (out.length >= limits.maxImages ||
          total + img.bytes.length > limits.maxTotalBytes) {
        continue;
      }
      total += img.bytes.length;
      out[batch[k]] = img;
    }
  }
  return out;
}

Future<CapturedImage?> _fetchOne(
  String url,
  http.Client client,
  ImageLimits limits,
  Map<String, String> headers,
) async {
  try {
    return await _get(
      Uri.parse(url),
      client,
      limits,
      headers,
    ).timeout(limits.timeout);
  } catch (_) {
    return null;
  }
}

Future<CapturedImage?> _get(
  Uri start,
  http.Client client,
  ImageLimits limits,
  Map<String, String> headers,
) async {
  var uri = start;
  for (var hop = 0; hop <= limits.maxRedirects; hop++) {
    if (!isPublicWebUrl(uri)) return null;
    final req = http.Request('GET', uri)
      ..followRedirects = false
      ..headers.addAll({'Accept': 'image/*', ...headers});
    final res = await client.send(req);
    if (res.isRedirect ||
        const {301, 302, 303, 307, 308}.contains(res.statusCode)) {
      final loc = res.headers['location'];
      await res.stream.drain<void>();
      if (loc == null) return null;
      uri = uri.resolve(loc);
      continue;
    }
    if (res.statusCode != 200) {
      await res.stream.drain<void>();
      return null;
    }
    final type = (res.headers['content-type'] ?? '').toLowerCase();
    final declared = res.contentLength;
    if (!(type.startsWith('image/') ||
            type.startsWith('application/octet-stream')) ||
        type.contains('svg') ||
        (declared != null && declared > limits.maxImageBytes)) {
      await res.stream.drain<void>();
      return null;
    }
    final buf = BytesBuilder(copy: false);
    await for (final chunk in res.stream) {
      buf.add(chunk);
      if (buf.length > limits.maxImageBytes) return null;
    }
    final bytes = buf.takeBytes();
    if (bytes.length < limits.minImageBytes) return null;
    final ext = sniffImageExtension(bytes);
    return ext == null ? null : CapturedImage(bytes, ext);
  }
  return null;
}
