import 'dart:typed_data';

/// Notices when an MRP keeps showing nothing but a single color.
class BlankScreenMonitor {
  /// Consecutive blank samples before the screen counts as stuck. Loading
  /// screens are often blank for a few seconds.
  static const int threshold = 10;

  int _blankSamples = 0;

  /// Adds a sample of the RGBA screen. Returns the color as `0xRRGGBB` once the
  /// screen has been blank for [threshold] samples, otherwise null.
  int? sample(Uint8List rgba) {
    final color = _singleColor(rgba);
    _blankSamples = color == null ? 0 : _blankSamples + 1;
    return _blankSamples == threshold ? color : null;
  }

  static int? _singleColor(Uint8List rgba) {
    if (rgba.isEmpty) return null;
    final red = rgba[0], green = rgba[1], blue = rgba[2];
    for (var i = 4; i < rgba.length; i += 4) {
      if (rgba[i] != red || rgba[i + 1] != green || rgba[i + 2] != blue) {
        return null;
      }
    }
    return red << 16 | green << 8 | blue;
  }
}
