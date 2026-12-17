import 'package:material_ui/material_ui.dart';

const List<Color> kPaleta = [
  Color(0xFF000000), // negro
  Color(0xFF0D2A8A), // azul bolígrafo
  Color(0xFF1E88E5), // azul claro
  Color(0xFFD32F2F), // rojo
  Color(0xFF2E7D32), // verde
  Color(0xFF6A1B9A), // morado
  Color(0xFF6D4C41), // marrón
  Color(0xFFEF6C00), // naranja
  Color(0xFF757575), // gris
];

/// Fila de colores para tocar. El último botón abre un selector libre.
class SelectorColor extends StatelessWidget {
  final Color actual;
  final ValueChanged<Color> alCambiar;
  const SelectorColor({super.key, required this.actual, required this.alCambiar});

  @override
  Widget build(BuildContext context) {
    final enPaleta = kPaleta.any((c) => c.toARGB32() == actual.withValues(alpha: 1).toARGB32());
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          for (final c in kPaleta)
            _Punto(
              color: c,
              marcado: c.toARGB32() == actual.withValues(alpha: 1).toARGB32(),
              onTap: () => alCambiar(c),
            ),
          _Punto(
            color: enPaleta ? Colors.white : actual.withValues(alpha: 1),
            marcado: !enPaleta,
            arcoiris: true,
            onTap: () async {
              final c = await elegirColorLibre(context, actual);
              if (c != null) alCambiar(c);
            },
          ),
        ],
      ),
    );
  }
}

class _Punto extends StatelessWidget {
  final Color color;
  final bool marcado;
  final bool arcoiris;
  final VoidCallback onTap;
  const _Punto({required this.color, required this.marcado, required this.onTap, this.arcoiris = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: arcoiris ? null : color,
            gradient: arcoiris
                ? const SweepGradient(colors: [
                    Colors.red, Colors.yellow, Colors.green, Colors.cyan,
                    Colors.blue, Colors.purple, Colors.red,
                  ])
                : null,
            border: Border.all(
              color: marcado ? Theme.of(context).colorScheme.primary : Colors.black26,
              width: marcado ? 3.5 : 1,
            ),
          ),
          child: arcoiris
              ? Center(
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// Selector libre de color: tono, intensidad y claridad.
Future<Color?> elegirColorLibre(BuildContext context, Color inicial) {
  var hsv = HSVColor.fromColor(inicial.withValues(alpha: 1));
  return showDialog<Color>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        Widget barra(String nombre, double valor, double max, List<Color> colores,
            ValueChanged<double> cambio) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nombre),
              Container(
                height: 14,
                margin: const EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  gradient: LinearGradient(colors: colores),
                ),
              ),
              Slider(value: valor, max: max, onChanged: (v) => setState(() => cambio(v))),
            ],
          );
        }

        return AlertDialog(
          title: const Text('Escoge el color'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 56,
                  decoration: BoxDecoration(
                    color: hsv.toColor(),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.black12),
                  ),
                ),
                const SizedBox(height: 12),
                barra('Color', hsv.hue, 360,
                    [for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor()],
                    (v) => hsv = hsv.withHue(v)),
                barra('Intensidad', hsv.saturation, 1,
                    [hsv.withSaturation(0).toColor(), hsv.withSaturation(1).toColor()],
                    (v) => hsv = hsv.withSaturation(v)),
                barra('Claridad', hsv.value, 1,
                    [Colors.black, hsv.withValue(1).toColor()],
                    (v) => hsv = hsv.withValue(v)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, hsv.toColor()), child: const Text('Usar')),
          ],
        );
      },
    ),
  );
}
