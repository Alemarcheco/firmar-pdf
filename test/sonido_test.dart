import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ventilador/sonido.dart';

void main() {
  test('genera un WAV válido para cada tipo y velocidad', () {
    for (final t in TipoVentilador.values) {
      for (final v in [1, 3]) {
        final wav = generarWav(
            AjustesSonido(tipo: t, velocidad: v, oscila: true, motor: true));
        expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
        expect(wav.length, 44 + muestreo * segundosBucle * 2);
      }
    }
  });

  test('el sonido no se satura ni queda en silencio', () {
    final m = generarMuestras(const AjustesSonido(
        tipo: TipoVentilador.pie, velocidad: 2, oscila: false, motor: true));
    var suma = 0.0;
    for (final x in m) {
      expect(x.abs() <= 1.0, isTrue);
      suma += x * x;
    }
    final rms = (suma / m.length);
    expect(rms > 0.005, isTrue);
  });

  test('el bucle empalma sin salto', () {
    final m = generarMuestras(const AjustesSonido(
        tipo: TipoVentilador.caja, velocidad: 3, oscila: true, motor: true));
    final Float32List f = m;
    final salto = (f.first - f.last).abs();
    expect(salto < 0.1, isTrue);
  });
}
