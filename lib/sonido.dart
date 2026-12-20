import 'dart:math' as math;
import 'dart:typed_data';

/// Tipos de ventilador que la app sabe imitar.
enum TipoVentilador {
  pie('De pie', 'Clásico de pie o de mesa'),
  techo('De techo', 'Aspas grandes, soplido suave'),
  caja('De caja', 'Más aire y más ruido'),
  torre('Torre', 'Siseo fino y parejo'),
  aire('Aire acond.', 'Zumbido grave y constante'),
  pc('De PC', 'Ventilador pequeño, más agudo');

  const TipoVentilador(this.nombre, this.detalle);
  final String nombre;
  final String detalle;
}

/// Ajustes con los que se genera un sonido.
class AjustesSonido {
  const AjustesSonido({
    required this.tipo,
    required this.velocidad,
    required this.oscila,
    required this.motor,
  });

  final TipoVentilador tipo;

  /// 1, 2 o 3.
  final int velocidad;

  /// Si el ventilador gira de lado a lado (el sonido va y viene).
  final bool oscila;

  /// Si se oye el zumbido eléctrico del motor.
  final bool motor;

  String get clave => '${tipo.name}-$velocidad-${oscila ? 1 : 0}-${motor ? 1 : 0}';
}

/// Parámetros acústicos de cada tipo.
class _Receta {
  const _Receta({
    required this.graves,
    required this.medios,
    required this.agudos,
    required this.corteBase,
    required this.corteExtra,
    required this.aspas,
    required this.rpm,
    required this.pulso,
    required this.tonoAspas,
    required this.zumbido,
  });

  /// Mezcla de ruido grave (marrón), medio (rosa) y agudo (blanco filtrado).
  final double graves, medios, agudos;

  /// Frecuencia de corte del filtro en velocidad 1 y cuánto sube por velocidad.
  final double corteBase, corteExtra;

  final int aspas;

  /// Vueltas por segundo en velocidad 1, 2 y 3.
  final List<double> rpm;

  /// Profundidad del "flap-flap" de las aspas (0..1).
  final double pulso;

  /// Nivel del tono de paso de aspas (sólo notable en ventiladores pequeños).
  final double tonoAspas;

  /// Nivel del zumbido eléctrico del motor.
  final double zumbido;
}

const _recetas = <TipoVentilador, _Receta>{
  TipoVentilador.pie: _Receta(
      graves: 0.55, medios: 0.45, agudos: 0.08, corteBase: 1400, corteExtra: 700,
      aspas: 3, rpm: [11, 15, 19], pulso: 0.10, tonoAspas: 0.0, zumbido: 0.010),
  TipoVentilador.techo: _Receta(
      graves: 0.80, medios: 0.25, agudos: 0.02, corteBase: 700, corteExtra: 300,
      aspas: 4, rpm: [1.5, 2.25, 3.0], pulso: 0.28, tonoAspas: 0.0, zumbido: 0.006),
  TipoVentilador.caja: _Receta(
      graves: 0.60, medios: 0.55, agudos: 0.15, corteBase: 1900, corteExtra: 900,
      aspas: 5, rpm: [14, 18, 22], pulso: 0.07, tonoAspas: 0.0, zumbido: 0.014),
  TipoVentilador.torre: _Receta(
      graves: 0.30, medios: 0.55, agudos: 0.25, corteBase: 2200, corteExtra: 900,
      aspas: 1, rpm: [20, 25, 30], pulso: 0.02, tonoAspas: 0.0, zumbido: 0.008),
  TipoVentilador.aire: _Receta(
      graves: 0.90, medios: 0.30, agudos: 0.05, corteBase: 900, corteExtra: 350,
      aspas: 2, rpm: [8, 10, 12], pulso: 0.03, tonoAspas: 0.0, zumbido: 0.030),
  TipoVentilador.pc: _Receta(
      graves: 0.25, medios: 0.55, agudos: 0.30, corteBase: 2600, corteExtra: 1200,
      aspas: 7, rpm: [25, 35, 45], pulso: 0.03, tonoAspas: 0.035, zumbido: 0.004),
};

/// Frecuencia de muestreo del audio generado.
const int muestreo = 44100;

/// Duración del bucle en segundos. Todas las modulaciones se ajustan para
/// que den vueltas enteras en este tiempo, así el bucle no tiene saltos.
const int segundosBucle = 16;

/// Genera un archivo WAV (mono, 16 bits) que se puede repetir sin cortes.
///
/// Es una función de nivel superior para poder llamarla con `compute`.
Uint8List generarWav(AjustesSonido a) {
  final muestras = generarMuestras(a);
  return _aWav(muestras);
}

/// Redondea una frecuencia para que dé vueltas enteras en el bucle.
double _ajustar(double f) {
  final vueltas = math.max(1, (f * segundosBucle).round());
  return vueltas / segundosBucle;
}

Float32List generarMuestras(AjustesSonido a) {
  final r = _recetas[a.tipo]!;
  final v = a.velocidad.clamp(1, 3);
  final n = muestreo * segundosBucle;
  // Se genera un trozo extra para fundir el final con el principio.
  final fundido = muestreo ~/ 2;
  final total = n + fundido;
  final rnd = math.Random(a.clave.hashCode);

  // Filtro paso bajo de un polo, más abierto a más velocidad.
  final corte = r.corteBase + r.corteExtra * (v - 1);
  final alfa = 1 - math.exp(-2 * math.pi * corte / muestreo);
  // Segundo filtro para suavizar todavía más los graves.
  final alfaGrave = 1 - math.exp(-2 * math.pi * (corte * 0.25) / muestreo);

  final vueltasSeg = r.rpm[v - 1];
  final fAspas = _ajustar(vueltasSeg * r.aspas);
  final fOscila = _ajustar(1 / 8); // una pasada cada 8 segundos
  final fRafaga = _ajustar(0.31);
  final fRed = 60.0; // zumbido de la corriente (múltiplo exacto del bucle)
  final fTono = _ajustar(vueltasSeg * r.aspas * 8);

  // Fase aleatoria de la oscilación de turbulencia.
  final faseRafaga = rnd.nextDouble() * 2 * math.pi;

  final salida = Float32List(total);
  double marron = 0, b0 = 0, b1 = 0, b2 = 0, b3 = 0, b4 = 0, b5 = 0, b6 = 0;
  double lp = 0, lp2 = 0, agudoPrev = 0, hp = 0, dc = 0;
  final alfaDc = 1 - math.exp(-2 * math.pi * 60 / muestreo);

  final nivelVel = 0.75 + 0.125 * (v - 1);

  for (var i = 0; i < total; i++) {
    final t = i / muestreo;
    final blanco = rnd.nextDouble() * 2 - 1;

    // Ruido marrón (graves).
    marron = (marron + 0.02 * blanco) / 1.02;
    // Ruido rosa (algoritmo de Paul Kellet).
    b0 = 0.99886 * b0 + blanco * 0.0555179;
    b1 = 0.99332 * b1 + blanco * 0.0750759;
    b2 = 0.96900 * b2 + blanco * 0.1538520;
    b3 = 0.86650 * b3 + blanco * 0.3104856;
    b4 = 0.55000 * b4 + blanco * 0.5329522;
    b5 = -0.7616 * b5 - blanco * 0.0168980;
    final rosa = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + blanco * 0.5362) * 0.11;
    b6 = blanco * 0.115926;
    // Agudo: blanco sin lo más grave.
    hp = 0.97 * (hp + blanco - agudoPrev);
    agudoPrev = blanco;

    var mezcla = r.graves * marron * 2.0 + r.medios * rosa + r.agudos * hp * 0.7;

    lp += alfa * (mezcla - lp);
    lp2 += alfaGrave * (lp - lp2);
    var s = lp * 0.9 + lp2 * 0.3;
    // Quitar lo que está por debajo de lo audible (sólo gasta volumen).
    dc += alfaDc * (s - dc);
    s -= dc;

    // Paso de las aspas: un "flap" periódico suave.
    final fase = 2 * math.pi * fAspas * t;
    final pulso = 1 - r.pulso * (0.5 + 0.5 * math.cos(fase)) * (0.8 + 0.2 * math.sin(fase * 0.5));
    s *= pulso;

    // Turbulencia lenta: el aire no es perfectamente parejo.
    s *= 1 + 0.05 * math.sin(2 * math.pi * fRafaga * t + faseRafaga);

    // Oscilación: el ventilador se acerca y se aleja.
    if (a.oscila) {
      final o = 0.5 + 0.5 * math.sin(2 * math.pi * fOscila * t);
      s *= 0.62 + 0.38 * o;
    }

    // Tono de aspas (ventiladores pequeños).
    if (r.tonoAspas > 0) {
      s += r.tonoAspas * nivelVel * math.sin(2 * math.pi * fTono * t);
    }

    // Zumbido del motor.
    if (a.motor) {
      s += r.zumbido *
          (math.sin(2 * math.pi * fRed * t) * 0.6 +
              math.sin(2 * math.pi * fRed * 2 * t) * 1.0 +
              math.sin(2 * math.pi * fRed * 3 * t) * 0.25);
    }

    salida[i] = s * nivelVel;
  }

  // Fundir el trozo extra con el principio para que el bucle no se note.
  final bucle = Float32List(n);
  for (var i = 0; i < n; i++) {
    bucle[i] = salida[i];
  }
  for (var i = 0; i < fundido; i++) {
    final k = i / fundido;
    final c = math.sqrt(k);
    final d = math.sqrt(1 - k);
    bucle[i] = salida[i] * c + salida[n + i] * d;
  }

  // Normalizar a un nivel cómodo.
  var pico = 0.0;
  for (final x in bucle) {
    final ax = x.abs();
    if (ax > pico) pico = ax;
  }
  if (pico > 0) {
    final g = 0.85 / pico;
    for (var i = 0; i < n; i++) {
      bucle[i] *= g;
    }
  }
  return bucle;
}

Uint8List _aWav(Float32List m) {
  final datos = m.length * 2;
  final b = ByteData(44 + datos);
  void texto(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  texto(0, 'RIFF');
  b.setUint32(4, 36 + datos, Endian.little);
  texto(8, 'WAVE');
  texto(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, 1, Endian.little); // mono
  b.setUint32(24, muestreo, Endian.little);
  b.setUint32(28, muestreo * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  texto(36, 'data');
  b.setUint32(40, datos, Endian.little);
  var o = 44;
  for (final x in m) {
    b.setInt16(o, (x.clamp(-1.0, 1.0) * 32767).round(), Endian.little);
    o += 2;
  }
  return b.buffer.asUint8List();
}
