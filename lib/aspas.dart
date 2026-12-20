import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'sonido.dart';

/// Dibujo animado del ventilador. Acelera y frena con inercia.
class Aspas extends StatefulWidget {
  const Aspas({
    super.key,
    required this.girando,
    required this.velocidad,
    required this.tipo,
  });

  final bool girando;
  final int velocidad;
  final TipoVentilador tipo;

  @override
  State<Aspas> createState() => _AspasState();
}

class _AspasState extends State<Aspas> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _ultimo = Duration.zero;
  double _angulo = 0;
  double _vel = 0; // vueltas por segundo actuales

  double get _objetivo {
    if (!widget.girando) return 0;
    final base = switch (widget.tipo) {
      TipoVentilador.techo => 0.6,
      TipoVentilador.pc => 3.2,
      TipoVentilador.torre => 2.4,
      _ => 1.8,
    };
    return base * (0.6 + 0.35 * widget.velocidad);
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration t) {
    final dt = ((t - _ultimo).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _ultimo = t;
    final objetivo = _objetivo;
    // Arranca más rápido de lo que frena, como un ventilador de verdad.
    final k = objetivo > _vel ? 1.4 : 0.55;
    _vel += (objetivo - _vel) * (1 - math.exp(-k * dt));
    if (_vel.abs() < 0.002 && objetivo == 0) _vel = 0;
    // Limitar el giro visible para que no "parpadee" hacia atrás.
    final visible = math.min(_vel, 2.2);
    _angulo = (_angulo + visible * 2 * math.pi * dt) % (2 * math.pi);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _Pintor(
        angulo: _angulo,
        tipo: widget.tipo,
        brillo: widget.girando ? 1 : 0.55,
        desenfoque: (_vel / 2.2).clamp(0.0, 1.0),
      ),
    );
  }
}

class _Pintor extends CustomPainter {
  _Pintor({
    required this.angulo,
    required this.tipo,
    required this.brillo,
    required this.desenfoque,
  });

  final double angulo;
  final TipoVentilador tipo;
  final double brillo;
  final double desenfoque;

  int get _numAspas => switch (tipo) {
        TipoVentilador.techo => 4,
        TipoVentilador.caja => 5,
        TipoVentilador.pc => 7,
        TipoVentilador.torre => 9,
        _ => 3,
      };

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final radio = size.shortestSide / 2;
    final celeste = const Color(0xFF6FC3FF);

    // Resplandor de fondo.
    canvas.drawCircle(
      c,
      radio,
      Paint()
        ..shader = RadialGradient(colors: [
          celeste.withValues(alpha: 0.18 * brillo),
          celeste.withValues(alpha: 0.0),
        ]).createShader(Rect.fromCircle(center: c, radius: radio)),
    );

    // Aro exterior.
    final aro = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = Colors.white.withValues(alpha: 0.22 + 0.2 * brillo);
    canvas.drawCircle(c, radio * 0.92, aro);

    // Aspas (con estelas cuando gira rápido).
    final estelas = (desenfoque * 4).round();
    for (var e = estelas; e >= 0; e--) {
      final a = angulo - e * 0.09;
      final alfa = e == 0 ? 0.92 : 0.18 * (1 - e / (estelas + 1));
      _dibujarAspas(canvas, c, radio * 0.82, a,
          celeste.withValues(alpha: alfa * (0.55 + 0.45 * brillo)));
    }

    // Rejilla delantera.
    final rejilla = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.13);
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(c, radio * 0.92 * i / 4.4, rejilla);
    }
    for (var i = 0; i < 24; i++) {
      final t = i * math.pi * 2 / 24;
      canvas.drawLine(
        c + Offset(math.cos(t), math.sin(t)) * radio * 0.2,
        c + Offset(math.cos(t), math.sin(t)) * radio * 0.92,
        rejilla,
      );
    }

    // Centro.
    canvas.drawCircle(c, radio * 0.15, Paint()..color = const Color(0xFF1E3554));
    canvas.drawCircle(
      c,
      radio * 0.15,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = celeste.withValues(alpha: 0.5 + 0.5 * brillo),
    );
    canvas.drawCircle(c, radio * 0.05, Paint()..color = celeste.withValues(alpha: brillo));
  }

  void _dibujarAspas(Canvas canvas, Offset c, double largo, double angulo, Color color) {
    final n = _numAspas;
    final pintura = Paint()..color = color;
    final ancho = switch (n) {
      >= 7 => 0.32,
      5 => 0.55,
      4 => 0.35,
      _ => 0.8,
    };
    for (var i = 0; i < n; i++) {
      final a = angulo + i * 2 * math.pi / n;
      final camino = Path();
      Offset p(double r, double t) => c + Offset(math.cos(t), math.sin(t)) * r;
      camino.moveTo(p(largo * 0.14, a - 0.25).dx, p(largo * 0.14, a - 0.25).dy);
      final punta1 = p(largo, a - ancho * 0.35);
      final punta2 = p(largo * 0.95, a + ancho * 0.55);
      final ctrl1 = p(largo * 0.6, a - ancho * 0.55);
      final ctrl2 = p(largo * 1.08, a + ancho * 0.1);
      final ctrl3 = p(largo * 0.5, a + ancho * 0.45);
      camino.quadraticBezierTo(ctrl1.dx, ctrl1.dy, punta1.dx, punta1.dy);
      camino.quadraticBezierTo(ctrl2.dx, ctrl2.dy, punta2.dx, punta2.dy);
      final fin = p(largo * 0.14, a + 0.25);
      camino.quadraticBezierTo(ctrl3.dx, ctrl3.dy, fin.dx, fin.dy);
      camino.close();
      canvas.drawPath(camino, pintura);
    }
  }

  @override
  bool shouldRepaint(_Pintor old) =>
      old.angulo != angulo || old.tipo != tipo || old.brillo != brillo;
}
