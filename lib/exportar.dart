import 'dart:typed_data';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'model.dart';

/// Posición de la línea base dentro de un renglón, en múltiplos del tamaño
/// de letra. Debe coincidir con lo que dibuja [pintarElemento] en pantalla.
/// DejaVu Sans: ascendente 0.928, descendente 0.236 (suma 1.164).
const double _baseEnRenglon =
    (kAltoRenglon - 1.0) / 2 + 0.928 / 1.164; // ≈ 0.922

/// Cuánto baja syncfusion la línea base respecto a la y que se le pasa.
const double kAscendentePdf = 0.928;

/// Escribe los elementos encima del PDF original y devuelve el PDF nuevo.
/// El contenido original no se toca (texto y gráficos siguen siendo vectores).
Future<Uint8List> exportarPdf({
  required Uint8List original,
  required Map<int, List<Elemento>> porPagina,
  required Uint8List fuente,
  String? contrasena,
}) async {
  final doc = sf.PdfDocument(inputBytes: original, password: contrasena);
  final fuentes = <double, sf.PdfTrueTypeFont>{};
  sf.PdfTrueTypeFont fuenteDe(double tam) =>
      fuentes.putIfAbsent(tam, () => sf.PdfTrueTypeFont(fuente, tam));

  for (final entry in porPagina.entries) {
    if (entry.value.isEmpty) continue;
    final page = doc.pages[entry.key];
    final g = page.graphics;
    g.save();
    _prepararCoordenadas(page, g);
    for (final e in entry.value) {
      _dibujar(g, e, fuenteDe);
    }
    g.restore();
  }
  final bytes = await doc.save();
  doc.dispose();
  return Uint8List.fromList(bytes);
}

/// Deja el sistema de coordenadas de [g] igual al de la página tal como se ve
/// (girada si la página tiene rotación y relativa a la zona visible).
void _prepararCoordenadas(sf.PdfPage page, sf.PdfGraphics g) {
  final w = page.size.width, h = page.size.height;
  switch (page.rotation) {
    case sf.PdfPageRotateAngle.rotateAngle90:
      g.translateTransform(0, h);
      g.rotateTransform(270);
    case sf.PdfPageRotateAngle.rotateAngle180:
      g.translateTransform(w, h);
      g.rotateTransform(180);
    case sf.PdfPageRotateAngle.rotateAngle270:
      g.translateTransform(w, 0);
      g.rotateTransform(90);
    default:
      break;
  }
}

sf.PdfColor _color(Color c) => sf.PdfColor(
      (c.r * 255).round(),
      (c.g * 255).round(),
      (c.b * 255).round(),
    );

void _dibujar(sf.PdfGraphics g, Elemento e,
    sf.PdfTrueTypeFont Function(double) fuenteDe) {
  final alfa = e.color.a;
  final transparente = alfa < 0.999;
  if (transparente) {
    g.save();
    g.setTransparency(alfa);
  }
  switch (e) {
    case Tinta t:
      final ancho = t.grosorPagina;
      final pen = sf.PdfPen(_color(t.color), width: ancho)
        ..lineCap = sf.PdfLineCap.round
        ..lineJoin = sf.PdfLineJoin.round;
      for (final s in t.trazos) {
        final p = s.map(t.aPagina).toList();
        if (p.isEmpty) continue;
        if (p.length < 2) {
          g.drawEllipse(
              Rect.fromCircle(center: p.first, radius: ancho / 2),
              brush: sf.PdfSolidBrush(_color(t.color)));
          continue;
        }
        g.drawPath(_caminoPdf(p), pen: pen);
      }
    case Texto t:
      final f = fuenteDe(t.tamano);
      final brush = sf.PdfSolidBrush(_color(t.color));
      final asc = t.tamano * kAscendentePdf;
      final r = t.renglones;
      for (var i = 0; i < r.length; i++) {
        if (r[i].isEmpty) continue;
        final base =
            t.pos.dy + i * t.tamano * kAltoRenglon + t.tamano * _baseEnRenglon;
        g.drawString(r[i], f,
            brush: brush,
            bounds: Rect.fromLTWH(t.pos.dx, base - asc, 0, 0));
      }
    case Rectangulo r:
      g.drawRectangle(
          brush: sf.PdfSolidBrush(_color(r.color)), bounds: r.rect);
  }
  if (transparente) g.restore();
}

/// Mismo suavizado que en pantalla, pasado a curvas Bézier cúbicas.
sf.PdfPath _caminoPdf(List<Offset> p) {
  final path = sf.PdfPath();
  if (p.length < 3) {
    path.addLine(p[0], p[1]);
    return path;
  }
  var actual = p[0];
  for (var i = 1; i < p.length - 1; i++) {
    final c = p[i];
    final fin = Offset((p[i].dx + p[i + 1].dx) / 2, (p[i].dy + p[i + 1].dy) / 2);
    final c1 = actual + (c - actual) * (2 / 3);
    final c2 = fin + (c - fin) * (2 / 3);
    path.addBezier(actual, c1, c2, fin);
    actual = fin;
  }
  path.addLine(actual, p.last);
  return path;
}
