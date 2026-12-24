import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

const kGitHubMirrors = ['https://ghfast.top', 'https://gh-proxy.com'];

/// Reads a small text asset such as an update manifest.
Future<Uint8List> fetchGitHubFile(Uri uri, {int maxBytes = 64 * 1024}) async {
  const timeout = Duration(seconds: 8);
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(uri).timeout(timeout);
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}', uri: uri);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      if (bytes.length + chunk.length > maxBytes) {
        throw const FormatException('Update manifest is too large');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  } finally {
    client.close(force: true);
  }
}

Future<bool> fileMatches(File file, int size, String sha256) async {
  return await file.exists() &&
      await file.length() == size &&
      (await crypto.sha256.bind(file.openRead()).first).toString() == sha256;
}
