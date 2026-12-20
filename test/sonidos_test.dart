import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('están los 6 sonidos grabados y son WAV válidos', () {
    for (final v in [1, 2, 3]) {
      for (final o in ['', '_osc']) {
        final b = File('assets/sonidos/v$v$o.wav').readAsBytesSync();
        expect(String.fromCharCodes(b.sublist(0, 4)), 'RIFF');
        final d = ByteData.sublistView(b);
        expect(d.getUint32(24, Endian.little), 44100);
        expect(b.length > 44100 * 2 * 5, isTrue);
      }
    }
  });
}
