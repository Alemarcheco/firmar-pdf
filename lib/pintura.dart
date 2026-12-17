import 'package:material_ui/material_ui.dart';

import 'model.dart';

/// Camino suavizado a partir de los puntos de un trazo
/// (curvas que pasan por el medio de cada par de puntos).
Path caminoSuave(List<Offset> p) {
  final path = Path();
  if (p.isEmpty) return path;
  path.moveTo(p.first.dx, p.first.dy);
  if (p.length < 3) {
    for (final q in p.skip(1)) {
      path.lineTo(q.dx, q.dy);
    }
    return path;
  }
  for (var i = 1; i < p.length - 1; i++) {
    final m = Offset((p[i].dx + p[i + 1].dx) / 2, (p[i].dy + p[i + 1].dy) / 2);
    path.quadraticBezierTo(p[i].dx, p[i].dy, m.dx, m.dy);
  }
  path.lineTo(p.last.dx, p.last.dy);
  return path;
}

void pintarTrazo(Canvas c, List<Offset> pts, Color color, double grosor) {
  if (pts.isEmpty) return;
  if (pts.length == 1 || (pts.first - pts.last).distance < 0.01 && pts.length < 3) {
    c.drawCircle(pts.first, grosor / 2, Paint()..color = color);
    return;
  }
  c.drawPath(
    caminoSuave(pts),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

TextStyle estiloTexto(Texto t) => TextStyle(
      fontFamily: kFuente,
      fontSize: t.tamano,
      color: t.color,
      height: 1.0,
    );

/// Mide el texto y guarda su ancho en el elemento.
void medirTexto(Texto t) {
  double ancho = 0;
  for (final r in t.renglones) {
    final tp = TextPainter(
      text: TextSpan(text: r.isEmpty ? ' ' : r, style: estiloTexto(t)),
      textDirection: TextDirection.ltr,
    )..layout();
    if (tp.width > ancho) ancho = tp.width;
  }
  t.anchoMedido = ancho;
}

/// Pinta un elemento. El lienzo debe estar en coordenadas de página.
void pintarElemento(Canvas c, Elemento e) {
  switch (e) {
    case Tinta t:
      c.save();
      c.translate(t.pos.dx, t.pos.dy);
      c.scale(t.escala);
      c.translate(-t.base.left, -t.base.top);
      for (final s in t.trazos) {
        pintarTrazo(c, s, t.color, t.grosor);
      }
      c.restore();
    case Texto t:
      medirTexto(t);
      final renglones = t.renglones;
      for (var i = 0; i < renglones.length; i++) {
        final tp = TextPainter(
          text: TextSpan(text: renglones[i], style: estiloTexto(t)),
          textDirection: TextDirection.ltr,
        )..layout();
        // Centra la línea dentro de su renglón, igual que al guardar el PDF.
        final y = t.pos.dy +
            i * t.tamano * kAltoRenglon +
            (t.tamano * kAltoRenglon - tp.height) / 2;
        tp.paint(c, Offset(t.pos.dx, y));
      }
    case Rectangulo r:
      c.drawRect(r.rect, Paint()..color = r.color);
  }
}
