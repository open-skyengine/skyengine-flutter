import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/skyengine/blank_screen_monitor.dart';

void main() {
  Uint8List screen(int red, int green, int blue) => Uint8List.fromList([
    for (var i = 0; i < 16; i++) ...[red, green, blue, 255],
  ]);

  test('reports the color once after enough blank samples', () {
    final monitor = BlankScreenMonitor();
    for (var i = 1; i < BlankScreenMonitor.threshold; i++) {
      expect(monitor.sample(screen(0, 0, 0)), isNull);
    }
    expect(monitor.sample(screen(255, 128, 1)), 0xff8001);
    expect(monitor.sample(screen(0, 0, 0)), isNull);
  });

  test('starts over when something is drawn', () {
    final monitor = BlankScreenMonitor();
    for (var i = 1; i < BlankScreenMonitor.threshold; i++) {
      monitor.sample(screen(0, 0, 0));
    }
    expect(monitor.sample(screen(0, 0, 0)..[33] = 1), isNull);
    expect(monitor.sample(screen(0, 0, 0)), isNull);
  });
}
