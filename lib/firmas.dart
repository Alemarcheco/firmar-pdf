import 'package:material_ui/material_ui.dart';

import 'almacen.dart';
import 'firma_pad.dart';
import 'model.dart';
import 'pintura.dart';

/// Hoja con las firmas guardadas. Al tocar una, la devuelve para ponerla.
/// Con [soloAdministrar] solo sirve para crear y borrar firmas.
Future<FirmaGuardada?> mostrarFirmas(BuildContext context, {bool soloAdministrar = false}) {
  return showModalBottomSheet<FirmaGuardada>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _HojaFirmas(soloAdministrar: soloAdministrar),
  );
}

class _HojaFirmas extends StatefulWidget {
  final bool soloAdministrar;
  const _HojaFirmas({required this.soloAdministrar});

  @override
  State<_HojaFirmas> createState() => _HojaFirmasState();
}

class _HojaFirmasState extends State<_HojaFirmas> {
  List<FirmaGuardada>? _firmas;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final f = await Almacen.firmas();
    if (mounted) setState(() => _firmas = f);
  }

  Future<void> _nueva() async {
    final f = await Navigator.push<FirmaGuardada>(
        context, MaterialPageRoute(builder: (_) => const FirmaPad()));
    if (f == null) return;
    await Almacen.agregarFirma(f);
    if (!mounted) return;
    if (widget.soloAdministrar) {
      _cargar();
    } else {
      Navigator.pop(context, f);
    }
  }

  Future<void> _borrar(int i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Borrar esta firma?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true) return;
    _firmas!.removeAt(i);
    await Almacen.guardarFirmas(_firmas!);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final f = _firmas;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.soloAdministrar ? 'Mis firmas' : 'Escoge la firma',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            if (f == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (f.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Todavía no tienes firmas guardadas. Haz una nueva y queda guardada para la próxima vez.'),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 260, childAspectRatio: 2.2, mainAxisSpacing: 8, crossAxisSpacing: 8),
                  itemCount: f.length,
                  itemBuilder: (_, i) => Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Colors.black12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: widget.soloAdministrar ? null : () => Navigator.pop(context, f[i]),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: VistaFirma(f[i]),
                            ),
                          ),
                          Positioned(
                            right: 0,
                            top: 0,
                            child: IconButton(
                              tooltip: 'Borrar firma',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => _borrar(i),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _nueva,
              icon: const Icon(Icons.draw),
              label: const Text('Hacer una firma nueva'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dibuja una firma ajustada a su espacio.
class VistaFirma extends StatelessWidget {
  final FirmaGuardada firma;
  const VistaFirma(this.firma, {super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _VistaPainter(firma.comoTinta()));
}

class _VistaPainter extends CustomPainter {
  final Tinta t;
  _VistaPainter(this.t);

  @override
  void paint(Canvas c, Size s) {
    final b = t.base;
    if (b.isEmpty) return;
    final k = (s.width / b.width) < (s.height / b.height) ? s.width / b.width : s.height / b.height;
    t.escala = k;
    t.pos = Offset((s.width - b.width * k) / 2, (s.height - b.height * k) / 2);
    pintarElemento(c, t);
  }

  @override
  bool shouldRepaint(covariant _VistaPainter old) => old.t != t;
}
