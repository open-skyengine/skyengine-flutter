import 'dart:convert';
import 'dart:typed_data';

/// Renders the crashed thread of an Android native crash report.
///
/// Reads the few fields it needs from AOSP's `tombstone.proto`; a report that
/// cannot be parsed is described as such instead of failing the whole log.
String describeTombstone(Uint8List bytes) {
  try {
    return _describe(bytes);
  } catch (error) {
    return 'Unreadable tombstone (${bytes.length} bytes): $error';
  }
}

String _describe(Uint8List bytes) {
  final tombstone = _Message(bytes);
  final threadId = tombstone.integer(6);
  final output = StringBuffer();

  final signal = tombstone.message(10);
  if (signal != null) {
    output.write(
      'signal ${signal.integer(1)} (${signal.string(2)}), '
      'code ${signal.integer(3)} (${signal.string(4)})',
    );
    if (signal.integer(8) != 0) {
      output.write(', fault addr ${_hex(signal.integer(9))}');
    }
    output.writeln();
  }
  final abortMessage = tombstone.string(14);
  if (abortMessage.isNotEmpty) output.writeln('abort message: $abortMessage');
  for (final cause in tombstone.messages(15)) {
    output.writeln('cause: ${cause.string(1)}');
  }

  for (final entry in tombstone.messages(16)) {
    final thread = entry.message(2);
    if (entry.integer(1) != threadId || thread == null) continue;
    output.writeln('thread: ${thread.string(2)} ($threadId)');
    var index = 0;
    for (final frame in thread.messages(4)) {
      final function = frame.string(4);
      final buildId = frame.string(8);
      output.write(
        '  #${'${index++}'.padLeft(2, '0')} pc ${_hex(frame.integer(1))}  '
        '${frame.string(6)}',
      );
      if (function.isNotEmpty) {
        output.write(' ($function+${frame.integer(5)})');
      }
      if (buildId.isNotEmpty) output.write(' (BuildId: $buildId)');
      output.writeln();
    }
  }
  return output.toString();
}

/// Addresses are unsigned, but Dart integers are not.
String _hex(int value) =>
    '0x${BigInt.from(value).toUnsigned(64).toRadixString(16)}';

/// The fields of one protobuf message, by field number.
class _Message {
  final Map<int, List<Object>> _fields = {};

  _Message(Uint8List bytes) {
    var offset = 0;
    int varint() {
      var value = 0;
      for (var shift = 0; ; shift += 7) {
        final byte = bytes[offset++];
        if (shift < 64) value |= (byte & 0x7f) << shift;
        if (byte < 0x80) return value;
      }
    }

    while (offset < bytes.length) {
      final tag = varint();
      final Object value;
      switch (tag & 7) {
        case 0:
          value = varint();
        case 1:
          value = Uint8List.sublistView(bytes, offset, offset += 8);
        case 2:
          final length = varint();
          value = Uint8List.sublistView(bytes, offset, offset += length);
        case 5:
          value = Uint8List.sublistView(bytes, offset, offset += 4);
        default:
          throw FormatException('Unsupported wire type ${tag & 7}');
      }
      (_fields[tag >> 3] ??= []).add(value);
    }
  }

  int integer(int field) => _fields[field]?.last as int? ?? 0;

  String string(int field) {
    final bytes = _fields[field]?.last as Uint8List?;
    return bytes == null ? '' : utf8.decode(bytes, allowMalformed: true);
  }

  Iterable<_Message> messages(int field) =>
      (_fields[field] ?? const []).map((it) => _Message(it as Uint8List));

  _Message? message(int field) => messages(field).lastOrNull;
}
