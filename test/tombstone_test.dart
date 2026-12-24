import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/services/tombstone.dart';

List<int> _varint(int value) => value < 0x80
    ? [value]
    : [value & 0x7f | 0x80, ..._varint(value >> 7)];

List<int> _int(int field, int value) => [
  ..._varint(field << 3),
  ..._varint(value),
];

List<int> _bytes(int field, List<int> value) => [
  ..._varint(field << 3 | 2),
  ..._varint(value.length),
  ...value,
];

List<int> _text(int field, String value) => _bytes(field, utf8.encode(value));

List<int> _thread(int id, String name, List<int> frame) => _bytes(16, [
  ..._int(1, id),
  ..._bytes(2, [..._int(1, id), ..._text(2, name), ..._bytes(4, frame)]),
]);

void main() {
  test('describes the signal and the crashed thread', () {
    final text = describeTombstone(
      Uint8List.fromList([
        ..._int(5, 100),
        ..._int(6, 300),
        ..._bytes(10, [
          ..._int(1, 11),
          ..._text(2, 'SIGSEGV'),
          ..._int(3, 1),
          ..._text(4, 'SEGV_MAPERR'),
          ..._int(8, 1),
          ..._int(9, 0xdead),
        ]),
        ..._text(14, 'aborted'),
        ..._bytes(15, _text(1, 'null pointer dereference')),
        ..._thread(100, 'main', _text(6, 'libc.so')),
        ..._thread(300, 'skyengine', [
          ..._int(1, 0x1234),
          ..._text(4, 'draw'),
          ..._int(5, 8),
          ..._text(6, 'libskyengine.so'),
          ..._text(8, 'abcd'),
        ]),
      ]),
    );

    expect(
      text,
      'signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0xdead\n'
      'abort message: aborted\n'
      'cause: null pointer dereference\n'
      'thread: skyengine (300)\n'
      '  #00 pc 0x1234  libskyengine.so (draw+8) (BuildId: abcd)\n',
    );
  });

  test('does not fail on a damaged report', () {
    expect(
      describeTombstone(Uint8List.fromList(_varint(10 << 3 | 2) + [50, 1])),
      startsWith('Unreadable tombstone (3 bytes)'),
    );
  });
}
