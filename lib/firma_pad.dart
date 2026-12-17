import 'package:material_ui/material_ui.dart';

import 'colores.dart';
import 'model.dart';
import 'pintura.dart';

const _grosores = <String, double>{'Fino': 2.2, 'Normal': 3.4, 'Grueso': 5.0};

/// Pantalla para hacer una firma nueva con el dedo o el ratón.
class FirmaPad extends StatefulWidget {
  final Color colorInicial;
  const FirmaPad({super.key, this.colorInicial = const Color(0xFF0D2A8A)});

  @override
  State<FirmaPad> createState() => _FirmaPadState();
}

class _FirmaPadState extends State<FirmaPad> {
  final List<List<Offset>> _trazos = [];
  List<Offset>? _actual;
  late Color _color = widget.colorInicial;
  double _grosor = 3.4;

  void _guardar() {
    if (_trazos.isEmpty) return;
    Navigator.pop(context, FirmaGuardada(_trazos, _grosor, _color));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nueva firma'),
        actions: [
          IconButton(
            tooltip: 'Deshacer',
            onPressed: _trazos.isEmpty ? null : () => setState(_trazos.removeLast),
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Borrar todo',
            onPressed: _trazos.isEmpty ? null : () => setState(_trazos.clear),
            icon: const Icon(Icons.delete_outline),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: _trazos.isEmpty ? null : _guardar,
              icon: const Icon(Icons.check),
              label: const Text('Listo'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: GestureDetector(
                    onPanStart: (d) => setState(() {
                      _actual = [d.localPosition];
                      _trazos.add(_actual!);
                    }),
                    onPanUpdate: (d) => setState(() => _actual?.add(d.localPosition)),
                    onPanEnd: (_) => _actual = null,
                    onTapUp: (d) => setState(() => _trazos.add([d.localPosition])),
                    child: CustomPaint(
                      painter: _PadPainter(_trazos, _color, _grosor),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
            SelectorColor(actual: _color, alCambiar: (c) => setState(() => _color = c)),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              child: SegmentedButton<double>(
                segments: [
                  for (final e in _grosores.entries)
                    ButtonSegment(value: e.value, label: Text(e.key)),
                ],
                selected: {_grosor},
                onSelectionChanged: (s) => setState(() => _grosor = s.first),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  final List<List<Offset>> trazos;
  final Color color;
  final double grosor;
  _PadPainter(this.trazos, this.color, this.grosor);

  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    final y = s.height * 0.68;
    c.drawLine(Offset(s.width * 0.08, y), Offset(s.width * 0.92, y),
        Paint()
          ..color = Colors.black26
          ..strokeWidth = 1.5);
    if (trazos.isEmpty) {
      final tp = TextPainter(
        text: const TextSpan(
            text: 'Firma aquí con el dedo o el ratón',
            style: TextStyle(color: Colors.black38, fontSize: 18)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(c, Offset((s.width - tp.width) / 2, y + 12));
    }
    for (final t in trazos) {
      pintarTrazo(c, t, color, grosor);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
