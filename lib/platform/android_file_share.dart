import 'package:flutter/services.dart';

class AndroidFileShare {
  static const MethodChannel _channel = MethodChannel('skyengine/file_share');

  /// Lets the user send a file in the app's own storage to another app.
  static Future<void> share(String path, String mimeType) =>
      _channel.invokeMethod<void>('shareFile', {
        'path': path,
        'mimeType': mimeType,
      });
}
