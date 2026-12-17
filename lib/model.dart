import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

/// Fuente única de la app: la misma en pantalla y dentro del PDF,
/// así el texto queda igual donde lo pusiste.
const String kFuente = 'DejaVuSans';

/// Alto de cada renglón de texto, en múltiplos del tamaño de letra.
const double kAltoRenglon = 1.25;

/// Todo lo que se pone encima de una página. Las coordenadas están en
/// puntos PDF de la página tal como se ve (origen arriba a la izquierda).
sealed class Elemento {
  Rect get caja;
  Color color;
  Elemento(this.color);

  void mover(Offset d);

  /// Cambia el tamaño arrastrando la esquina de abajo a la derecha.
  void redimensionar(Offset nuevaEsquina);

  Elemento copia();
  Map<String, dynamic> toJson();

  static Elemento fromJson(Map<String, dynamic> j) {
    switch (j['t']) {
      case 'tinta':
        return Tinta.fromJson(j);
      case 'texto':
        return Texto.fromJson(j);
      default:
        return Rectangulo.fromJson(j);
    }
  }
}

/// Trazos a mano (una firma, un garabato, una marca).
/// Los trazos se guardan en un espacio "base" y se muestran en [pos] con [escala].
class Tinta extends Elemento {
  final List<List<Offset>> trazos;
  double grosor; // en unidades base
  Offset pos;
  double escala;
  Rect _base = Rect.zero;

  Tinta({
    required this.trazos,
    required this.grosor,
    required Color color,
    this.pos = Offset.zero,
    this.escala = 1,
  }) : super(color) {
    _recalcularBase();
  }

  /// Crea la tinta para que su caja empiece en [arribaIzq] y mida [ancho].
  factory Tinta.colocada(List<List<Offset>> trazos, double grosor, Color color,
      Offset arribaIzq, double ancho) {
    final t = Tinta(trazos: trazos, grosor: grosor, color: color);
    final b = t.base;
    t.escala = b.width > 0 ? ancho / b.width : 1;
    t.pos = arribaIzq;
    return t;
  }

  Rect get base => _base;

  void _recalcularBase() {
    if (trazos.every((s) => s.isEmpty)) {
      _base = Rect.zero;
      return;
    }
    double l = double.infinity, t = double.infinity;
    double r = -double.infinity, b = -double.infinity;
    for (final s in trazos) {
      for (final p in s) {
        l = math.min(l, p.dx);
        t = math.min(t, p.dy);
        r = math.max(r, p.dx);
        b = math.max(b, p.dy);
      }
    }
    final m = grosor / 2;
    _base = Rect.fromLTRB(l - m, t - m, r + m, b + m);
  }

  /// Punto base -> punto de página.
  Offset aPagina(Offset p) => pos + (p - _base.topLeft) * escala;

  /// Punto de página -> punto base.
  Offset aBase(Offset p) => (p - pos) / escala + _base.topLeft;

  double get grosorPagina => grosor * escala;

  /// Agrega un trazo dado en coordenadas de página sin mover lo que ya hay.
  void agregarTrazoPagina(List<Offset> enPagina) {
    final viejo = _base.topLeft;
    trazos.add(enPagina.map(aBase).toList());
    _recalcularBase();
    pos = pos + (_base.topLeft - viejo) * escala;
  }

  @override
  Rect get caja => Rect.fromLTWH(
      pos.dx, pos.dy, _base.width * escala, _base.height * escala);

  @override
  void mover(Offset d) => pos += d;

  @override
  void redimensionar(Offset nuevaEsquina) {
    final ancho = nuevaEsquina.dx - pos.dx;
    if (_base.width <= 0) return;
    escala = math.max(ancho, 8) / _base.width;
  }

  @override
  Tinta copia() => Tinta(
        trazos: trazos.map((s) => List<Offset>.of(s)).toList(),
        grosor: grosor,
        color: color,
        pos: pos,
        escala: escala,
      );

  @override
  Map<String, dynamic> toJson() => {
        't': 'tinta',
        'c': color.toARGB32(),
        'g': grosor,
        'x': pos.dx,
        'y': pos.dy,
        'e': escala,
        's': trazos
            .map((s) => s.expand((p) => [_r(p.dx), _r(p.dy)]).toList())
            .toList(),
      };

  factory Tinta.fromJson(Map<String, dynamic> j) => Tinta(
        color: Color(j['c'] as int),
        grosor: (j['g'] as num).toDouble(),
        pos: Offset((j['x'] as num).toDouble(), (j['y'] as num).toDouble()),
        escala: (j['e'] as num).toDouble(),
        trazos: (j['s'] as List).map((s) {
          final l = (s as List).cast<num>();
          return [
            for (var i = 0; i + 1 < l.length; i += 2)
              Offset(l[i].toDouble(), l[i + 1].toDouble())
          ];
        }).toList(),
      );
}

double _r(double v) => (v * 100).roundToDouble() / 100;

/// Texto escrito (nombre, fecha, una X, una nota...).
class Texto extends Elemento {
  String texto;
  double tamano; // puntos PDF
  Offset pos;
  Texto({
    required this.texto,
    required this.tamano,
    required this.pos,
    required Color color,
  }) : super(color);

  List<String> get renglones => texto.split('\n');

  /// Ancho aproximado; el editor lo corrige con la medida real de la fuente.
  double anchoMedido = 0;

  @override
  Rect get caja => Rect.fromLTWH(pos.dx, pos.dy,
      math.max(anchoMedido, tamano), renglones.length * tamano * kAltoRenglon);

  @override
  void mover(Offset d) => pos += d;

  @override
  void redimensionar(Offset nuevaEsquina) {
    final alto = nuevaEsquina.dy - pos.dy;
    final nuevo = alto / (renglones.length * kAltoRenglon);
    if (anchoMedido > 0) anchoMedido *= nuevo / tamano;
    tamano = nuevo.clamp(4.0, 200.0);
  }

  @override
  Texto copia() =>
      Texto(texto: texto, tamano: tamano, pos: pos, color: color)
        ..anchoMedido = anchoMedido;

  @override
  Map<String, dynamic> toJson() => {
        't': 'texto',
        'c': color.toARGB32(),
        'txt': texto,
        'tam': tamano,
        'x': pos.dx,
        'y': pos.dy,
      };

  factory Texto.fromJson(Map<String, dynamic> j) => Texto(
        texto: j['txt'] as String,
        tamano: (j['tam'] as num).toDouble(),
        pos: Offset((j['x'] as num).toDouble(), (j['y'] as num).toDouble()),
        color: Color(j['c'] as int),
      );
}

/// Rectángulo relleno: para tapar algo (blanco) o resaltar (color con transparencia).
class Rectangulo extends Elemento {
  Rect rect;
  Rectangulo(this.rect, Color color) : super(color);

  @override
  Rect get caja => rect;

  @override
  void mover(Offset d) => rect = rect.shift(d);

  @override
  void redimensionar(Offset nuevaEsquina) {
    rect = Rect.fromLTRB(rect.left, rect.top,
        math.max(nuevaEsquina.dx, rect.left + 4),
        math.max(nuevaEsquina.dy, rect.top + 4));
  }

  @override
  Rectangulo copia() => Rectangulo(rect, color);

  @override
  Map<String, dynamic> toJson() => {
        't': 'rect',
        'c': color.toARGB32(),
        'l': rect.left,
        'tp': rect.top,
        'r': rect.right,
        'b': rect.bottom,
      };

  factory Rectangulo.fromJson(Map<String, dynamic> j) => Rectangulo(
        Rect.fromLTRB((j['l'] as num).toDouble(), (j['tp'] as num).toDouble(),
            (j['r'] as num).toDouble(), (j['b'] as num).toDouble()),
        Color(j['c'] as int),
      );
}

/// Una firma guardada para reusar.
class FirmaGuardada {
  final List<List<Offset>> trazos;
  final double grosor;
  final Color color;
  FirmaGuardada(this.trazos, this.grosor, this.color);

  Tinta comoTinta() =>
      Tinta(trazos: trazos, grosor: grosor, color: color);

  String codificar() => jsonEncode(comoTinta().toJson());

  static FirmaGuardada decodificar(String s) {
    final t = Tinta.fromJson(jsonDecode(s) as Map<String, dynamic>);
    return FirmaGuardada(t.trazos, t.grosor, t.color);
  }
}
