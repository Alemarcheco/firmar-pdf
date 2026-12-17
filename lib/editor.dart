import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import 'almacen.dart';
import 'colores.dart';
import 'exportar.dart';
import 'firmas.dart';
import 'model.dart';
import 'pintura.dart';

enum Herramienta { mover, lapiz, texto, tapar, resaltar }

enum _Gesto { ninguno, vista, trazo, mover, redim, rect }

const _grosoresLapiz = <String, double>{'Fino': 0.9, 'Normal': 1.6, 'Grueso': 2.8};

class Editor extends StatefulWidget {
  final Uint8List bytes;
  final String nombre;
  const Editor({super.key, required this.bytes, required this.nombre});

  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  PdfDocument? _doc;
  String? _contrasena;
  String? _error;
  int _pag = 0;

  Map<int, List<Elemento>> _elem = {};
  final List<Map<int, List<Elemento>>> _historial = [];
  Herramienta _herr = Herramienta.mover;
  Color _color = kPaleta[1];
  double _grosorLapiz = 1.6;
  Elemento? _sel;
  Tinta? _sesion;
  bool _cambios = false;
  bool _guardando = false;

  // Vista
  double _esc = 1;
  Offset _off = Offset.zero;
  Size _vp = Size.zero;
  double _escAjuste = 1;
  bool _necesitaAjuste = true;
  ui.Image? _imgBase;
  ui.Image? _imgDetalle;
  Rect _rectDetalle = Rect.zero;
  int _genBase = 0, _genDetalle = 0;
  Timer? _timerDetalle;

  // Gestos
  int _punteros = 0;
  _Gesto _gesto = _Gesto.ninguno;
  List<Offset>? _trazo;
  Offset? _inicioRect;
  Rect? _rectNuevo;
  double _escIni = 1, _factorIni = 1;
  Offset _offIni = Offset.zero, _focalIni = Offset.zero;
  int _cuentaIni = 1;
  Offset _ultimo = Offset.zero;
  bool _historialHecho = false;

  final _foco = FocusNode();

  @override
  void initState() {
    super.initState();
    _abrir();
  }

  @override
  void dispose() {
    _timerDetalle?.cancel();
    _imgBase?.dispose();
    _imgDetalle?.dispose();
    _doc?.dispose();
    _foco.dispose();
    super.dispose();
  }

  Future<void> _abrir() async {
    try {
      final doc = await PdfDocument.openData(
        widget.bytes,
        sourceName: '${widget.nombre}#${widget.bytes.length}#${DateTime.now().microsecondsSinceEpoch}',
        passwordProvider: () async {
          final c = await _pedirContrasena();
          _contrasena = c;
          return c;
        },
      );
      if (!mounted) {
        doc.dispose();
        return;
      }
      setState(() => _doc = doc);
      _renderBase();
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo abrir el PDF.\n$e');
    }
  }

  Future<String?> _pedirContrasena() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Este PDF tiene contraseña'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Contraseña'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Abrir')),
        ],
      ),
    );
  }

  // ---------- Páginas e imágenes ----------

  PdfPage get _pagina => _doc!.pages[_pag];
  Size get _tamPagina => Size(_pagina.width, _pagina.height);
  List<Elemento> get _lista => _elem.putIfAbsent(_pag, () => []);

  void _ajustar() {
    if (_doc == null || _vp.isEmpty) return;
    final t = _tamPagina;
    final k = math.min((_vp.width - 24) / t.width, (_vp.height - 24) / t.height);
    _escAjuste = k;
    _esc = k;
    _off = Offset((_vp.width - t.width * k) / 2, (_vp.height - t.height * k) / 2);
    _programarDetalle();
  }

  Future<void> _renderBase() async {
    final gen = ++_genBase;
    final page = _pagina;
    final w = math.min(1800.0, page.width * 3);
    final h = w * page.height / page.width;
    final img = await page.render(
      fullWidth: w,
      fullHeight: h,
      width: w.round(),
      height: h.round(),
      backgroundColor: 0xFFFFFFFF,
    );
    if (img == null) return;
    final im = await img.createImage();
    img.dispose();
    if (!mounted || gen != _genBase) {
      im.dispose();
      return;
    }
    setState(() {
      _imgBase?.dispose();
      _imgBase = im;
    });
    _programarDetalle();
  }

  void _programarDetalle() {
    _timerDetalle?.cancel();
    _timerDetalle = Timer(const Duration(milliseconds: 180), _renderDetalle);
  }

  Future<void> _renderDetalle() async {
    if (!mounted || _doc == null || _imgBase == null || _vp.isEmpty) return;
    final gen = ++_genDetalle;
    final page = _pagina;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final k = _esc * dpr; // píxeles por punto
    final kBase = _imgBase!.width / page.width;
    if (k <= kBase * 1.05) {
      if (_imgDetalle != null) {
        setState(() {
          _imgDetalle?.dispose();
          _imgDetalle = null;
        });
      }
      return;
    }
    final visible = Rect.fromLTWH(-_off.dx / _esc, -_off.dy / _esc, _vp.width / _esc, _vp.height / _esc)
        .intersect(Offset.zero & _tamPagina);
    if (visible.width <= 0 || visible.height <= 0) return;
    final x = (visible.left * k).floor();
    final y = (visible.top * k).floor();
    final w = (visible.width * k).ceil();
    final h = (visible.height * k).ceil();
    final img = await page.render(
      x: x,
      y: y,
      width: w,
      height: h,
      fullWidth: page.width * k,
      fullHeight: page.height * k,
      backgroundColor: 0xFFFFFFFF,
    );
    if (img == null) return;
    final im = await img.createImage();
    img.dispose();
    if (!mounted || gen != _genDetalle) {
      im.dispose();
      return;
    }
    setState(() {
      _imgDetalle?.dispose();
      _imgDetalle = im;
      _rectDetalle = Rect.fromLTWH(x / k, y / k, w / k, h / k);
    });
  }

  void _irAPagina(int n) {
    if (_doc == null || n < 0 || n >= _doc!.pages.length || n == _pag) return;
    setState(() {
      _pag = n;
      _sel = null;
      _sesion = null;
      _imgBase?.dispose();
      _imgBase = null;
      _imgDetalle?.dispose();
      _imgDetalle = null;
      _genDetalle++;
      _ajustar();
    });
    _renderBase();
  }

  Future<void> _elegirPagina() async {
    final total = _doc!.pages.length;
    final ctrl = TextEditingController(text: '${_pag + 1}');
    final n = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ir a la página'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(helperText: 'De 1 a $total'),
          onSubmitted: (v) => Navigator.pop(c, int.tryParse(v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, int.tryParse(ctrl.text)), child: const Text('Ir')),
        ],
      ),
    );
    if (n != null) _irAPagina(n.clamp(1, total) - 1);
  }

  // ---------- Coordenadas ----------

  Offset _aPagina(Offset s) => (s - _off) / _esc;
  Offset _aPantalla(Offset p) => _off + p * _esc;

  void _zoomEn(Offset foco, double factor) {
    final nueva = (_esc * factor).clamp(_escAjuste * 0.5, _escAjuste * 12);
    final p = _aPagina(foco);
    setState(() {
      _esc = nueva;
      _off = foco - p * _esc;
    });
    _programarDetalle();
  }

  // ---------- Historial ----------

  void _guardarHistorial() {
    _historial.add({for (final e in _elem.entries) e.key: e.value.map((x) => x.copia()).toList()});
    if (_historial.length > 80) _historial.removeAt(0);
    _cambios = true;
  }

  void _deshacer() {
    if (_historial.isEmpty) return;
    setState(() {
      _elem = _historial.removeLast();
      _sel = null;
      _sesion = null;
      _cambios = true;
    });
  }

  // ---------- Gestos ----------

  Elemento? _elementoEn(Offset p) {
    final tol = 8 / _esc;
    for (final e in _lista.reversed) {
      if (e.caja.inflate(tol).contains(p)) return e;
    }
    return null;
  }

  Rect _cajaSel(Elemento e) => e.caja.inflate(5 / _esc);

  bool _sobreAgarradera(Offset pantalla) {
    final s = _sel;
    if (s == null) return false;
    return (_aPantalla(_cajaSel(s).bottomRight) - pantalla).distance < 30;
  }

  void _iniciarVista(Offset focal, double factor, int cuenta) {
    _escIni = _esc;
    _offIni = _off;
    _focalIni = focal;
    _factorIni = factor;
    _cuentaIni = cuenta;
  }

  void _alEmpezar(ScaleStartDetails d) {
    if (_doc == null) return;
    _historialHecho = false;
    if (d.pointerCount >= 2) {
      _gesto = _Gesto.vista;
      _iniciarVista(d.localFocalPoint, 1, d.pointerCount);
      return;
    }
    final p = _aPagina(d.localFocalPoint);
    switch (_herr) {
      case Herramienta.lapiz:
        _gesto = _Gesto.trazo;
        setState(() {
          _sel = null;
          _trazo = [p];
        });
      case Herramienta.tapar:
      case Herramienta.resaltar:
        _gesto = _Gesto.rect;
        _inicioRect = p;
        setState(() {
          _sel = null;
          _rectNuevo = Rect.fromPoints(p, p);
        });
      case Herramienta.mover:
      case Herramienta.texto:
        if (_sobreAgarradera(d.localFocalPoint)) {
          _gesto = _Gesto.redim;
          return;
        }
        final e = _elementoEn(p);
        if (e != null) {
          _gesto = _Gesto.mover;
          _ultimo = p;
          setState(() => _sel = e);
        } else {
          _gesto = _Gesto.vista;
          _iniciarVista(d.localFocalPoint, 1, 1);
        }
    }
  }

  void _alActualizar(ScaleUpdateDetails d) {
    if (_doc == null) return;
    if (d.pointerCount >= 2 && _gesto != _Gesto.vista) {
      setState(() {
        _trazo = null;
        _rectNuevo = null;
      });
      _gesto = _Gesto.vista;
      _iniciarVista(d.localFocalPoint, d.scale, d.pointerCount);
    }
    if (_gesto == _Gesto.vista && d.pointerCount != _cuentaIni) {
      _iniciarVista(d.localFocalPoint, d.scale, d.pointerCount);
    }
    final p = _aPagina(d.localFocalPoint);
    switch (_gesto) {
      case _Gesto.vista:
        final nueva = (_escIni * d.scale / _factorIni).clamp(_escAjuste * 0.5, _escAjuste * 12);
        final pIni = (_focalIni - _offIni) / _escIni;
        setState(() {
          _esc = nueva;
          _off = d.localFocalPoint - pIni * nueva;
        });
        _programarDetalle();
      case _Gesto.trazo:
        final t = _trazo;
        if (t == null) return;
        if ((t.last - p).distance * _esc < 1.2) return;
        setState(() => t.add(p));
      case _Gesto.rect:
        if (_inicioRect == null) return;
        setState(() => _rectNuevo = Rect.fromPoints(_inicioRect!, p));
      case _Gesto.mover:
        if (!_historialHecho) {
          _guardarHistorial();
          _historialHecho = true;
        }
        setState(() {
          _sel?.mover(p - _ultimo);
          _ultimo = p;
        });
      case _Gesto.redim:
        if (!_historialHecho) {
          _guardarHistorial();
          _historialHecho = true;
        }
        setState(() => _sel?.redimensionar(p));
      case _Gesto.ninguno:
        break;
    }
  }

  void _alTerminar(ScaleEndDetails d) {
    switch (_gesto) {
      case _Gesto.trazo:
        final t = _trazo;
        if (t != null && t.isNotEmpty) _terminarTrazo(t);
      case _Gesto.rect:
        final r = _rectNuevo;
        if (r != null && r.width * _esc > 6 && r.height * _esc > 6) {
          _guardarHistorial();
          final color = _herr == Herramienta.tapar ? Colors.white : _color.withValues(alpha: 0.35);
          _lista.add(Rectangulo(r, color));
        }
      default:
        break;
    }
    setState(() {
      _trazo = null;
      _rectNuevo = null;
      _inicioRect = null;
    });
    _gesto = _Gesto.ninguno;
  }

  void _terminarTrazo(List<Offset> t) {
    _guardarHistorial();
    final s = _sesion;
    if (s != null &&
        _lista.contains(s) &&
        s.color == _color &&
        (s.grosorPagina - _grosorLapiz).abs() < 0.01 &&
        s.caja.inflate(90).contains(t.first)) {
      s.agregarTrazoPagina(t);
    } else {
      final nueva = Tinta(trazos: [t], grosor: _grosorLapiz, color: _color);
      nueva.pos = nueva.base.topLeft;
      _lista.add(nueva);
      _sesion = nueva;
    }
  }

  Future<void> _alTocar(TapUpDetails d) async {
    if (_doc == null) return;
    final p = _aPagina(d.localPosition);
    switch (_herr) {
      case Herramienta.lapiz:
        setState(() => _terminarTrazo([p]));
      case Herramienta.texto:
        final e = _elementoEn(p);
        if (e is Texto) {
          setState(() => _sel = e);
          await _editarTexto(e);
        } else if (e != null) {
          setState(() => _sel = e);
        } else {
          await _nuevoTexto(p);
        }
      case Herramienta.mover:
        final e = _elementoEn(p);
        if (e != null && e == _sel && e is Texto) {
          await _editarTexto(e);
        } else {
          setState(() => _sel = e);
        }
      case Herramienta.tapar:
      case Herramienta.resaltar:
        setState(() => _sel = _elementoEn(p));
    }
  }

  void _alRueda(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || _doc == null) return;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (ctrl) {
      _zoomEn(e.localPosition, math.exp(-e.scrollDelta.dy / 300));
    } else {
      final shift = HardwareKeyboard.instance.isShiftPressed;
      final delta = shift ? Offset(e.scrollDelta.dy, 0) : e.scrollDelta;
      setState(() => _off -= delta);
      _programarDetalle();
    }
  }

  // ---------- Texto ----------

  double get _tamTextoInicial => (_tamPagina.width / 50).clamp(8.0, 40.0);

  Future<String?> _dialogoTexto(String inicial) async {
    final recientes = await Almacen.textosRecientes();
    if (!mounted) return null;
    final ctrl = TextEditingController(text: inicial);
    final hoy = DateTime.now();
    final fecha =
        '${hoy.day.toString().padLeft(2, '0')}/${hoy.month.toString().padLeft(2, '0')}/${hoy.year}';
    final rapidos = <String>{fecha, '✓', 'X', ...recientes};
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(inicial.isEmpty ? 'Escribir texto' : 'Cambiar texto'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                minLines: 1,
                maxLines: 5,
                decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Nombre, fecha, nota...'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in rapidos)
                    ActionChip(
                      label: Text(r == fecha ? 'Hoy: $r' : r),
                      onPressed: () => Navigator.pop(c, r),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Poner')),
        ],
      ),
    );
  }

  Future<void> _nuevoTexto(Offset p) async {
    final s = await _dialogoTexto('');
    if (s == null || s.trim().isEmpty || !mounted) return;
    Almacen.recordarTexto(s);
    final tam = _tamTextoInicial;
    final t = Texto(texto: s, tamano: tam, pos: p - Offset(0, tam * kAltoRenglon / 2), color: _color);
    medirTexto(t);
    setState(() {
      _guardarHistorial();
      _lista.add(t);
      _sel = t;
    });
  }

  Future<void> _editarTexto(Texto t) async {
    final s = await _dialogoTexto(t.texto);
    if (s == null || !mounted) return;
    setState(() {
      _guardarHistorial();
      if (s.trim().isEmpty) {
        _lista.remove(t);
        _sel = null;
      } else {
        Almacen.recordarTexto(s);
        t.texto = s;
        medirTexto(t);
      }
    });
  }

  // ---------- Firma ----------

  Future<void> _ponerFirma() async {
    if (_doc == null) return;
    final f = await mostrarFirmas(context);
    if (f == null || !mounted) return;
    final tam = _tamPagina;
    final centro = _aPagina(Offset(_vp.width / 2, _vp.height / 2));
    final c = Offset(centro.dx.clamp(0, tam.width), centro.dy.clamp(0, tam.height));
    final t = Tinta.colocada(
      f.trazos.map((s) => List<Offset>.of(s)).toList(),
      f.grosor,
      f.color,
      Offset.zero,
      tam.width * 0.3,
    );
    t.pos = c - Offset(t.caja.width / 2, t.caja.height / 2);
    setState(() {
      _guardarHistorial();
      _lista.add(t);
      _sel = t;
      _herr = Herramienta.mover;
    });
  }

  // ---------- Acciones sobre lo seleccionado ----------

  void _escalarSel(double f) {
    final s = _sel;
    if (s == null) return;
    setState(() {
      _guardarHistorial();
      final c = s.caja.center;
      switch (s) {
        case Tinta t:
          t.escala *= f;
        case Texto t:
          t.tamano = (t.tamano * f).clamp(4.0, 200.0);
          medirTexto(t);
        case Rectangulo r:
          r.rect = Rect.fromCenter(center: c, width: r.rect.width * f, height: r.rect.height * f);
      }
      s.mover(c - s.caja.center);
    });
  }

  void _colorSel(Color c) {
    final s = _sel;
    setState(() {
      _color = c;
      if (s == null) return;
      _guardarHistorial();
      s.color = s is Rectangulo && s.color.a < 0.999 ? c.withValues(alpha: 0.35) : c;
    });
  }

  void _borrarSel() {
    final s = _sel;
    if (s == null) return;
    setState(() {
      _guardarHistorial();
      _lista.remove(s);
      _sel = null;
      if (_sesion == s) _sesion = null;
    });
  }

  void _copiarATodas() {
    final s = _sel;
    if (s == null || _doc == null) return;
    final n = _doc!.pages.length;
    setState(() {
      _guardarHistorial();
      for (var i = 0; i < n; i++) {
        if (i == _pag) continue;
        _elem.putIfAbsent(i, () => []).add(s.copia());
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copiado en las ${n - 1} páginas restantes, en el mismo lugar.')),
    );
  }

  // ---------- Guardar ----------

  String get _nombreSalida {
    var n = widget.nombre;
    if (n.toLowerCase().endsWith('.pdf')) n = n.substring(0, n.length - 4);
    return '${n}_firmado.pdf';
  }

  Future<Uint8List> _generar() async {
    final fuente = (await rootBundle.load('assets/fonts/DejaVuSans.ttf')).buffer.asUint8List();
    return exportarPdf(
      original: widget.bytes,
      porPagina: _elem,
      fuente: fuente,
      contrasena: _contrasena,
    );
  }

  Future<void> _guardar({bool compartir = false}) async {
    if (_guardando || _doc == null) return;
    setState(() {
      _guardando = true;
      _sel = null;
    });
    final msg = ScaffoldMessenger.of(context);
    try {
      final bytes = await _generar();
      if (compartir) {
        final dir = await getTemporaryDirectory();
        final f = File('${dir.path}/$_nombreSalida');
        await f.writeAsBytes(bytes);
        await SharePlus.instance.share(ShareParams(
          files: [XFile(f.path, mimeType: 'application/pdf', name: _nombreSalida)],
          subject: _nombreSalida,
        ));
        _cambios = false;
      } else {
        final uri = await FilePicker.saveFile(
          dialogTitle: 'Guardar PDF firmado',
          fileName: _nombreSalida,
          bytes: bytes,
          mimeType: 'application/pdf',
          windowsOptions: const WindowsOptions(saveExtensions: ['pdf']),
        );
        if (uri != null) {
          _cambios = false;
          msg.showSnackBar(const SnackBar(content: Text('PDF guardado.')));
        }
      }
    } catch (e) {
      msg.showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<bool> _confirmarSalida() async {
    if (!_cambios) return true;
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Salir sin guardar?'),
        content: const Text('Los cambios que no guardaste se pierden.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Quedarme')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Salir')),
        ],
      ),
    );
    return r == true;
  }

  // ---------- Interfaz ----------

  @override
  Widget build(BuildContext context) {
    final esAndroid = !kIsWeb && Platform.isAndroid;
    return PopScope(
      canPop: !_cambios,
      onPopInvokedWithResult: (hecho, _) async {
        if (hecho) return;
        final nav = Navigator.of(context);
        if (await _confirmarSalida()) {
          _cambios = false;
          nav.pop();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _deshacer,
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): _guardar,
          const SingleActivator(LogicalKeyboardKey.delete): _borrarSel,
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _irAPagina(_pag + 1),
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _irAPagina(_pag - 1),
          const SingleActivator(LogicalKeyboardKey.escape): () => setState(() => _sel = null),
        },
        child: Focus(
          focusNode: _foco,
          autofocus: true,
          child: Scaffold(
            appBar: AppBar(
              title: Text(widget.nombre, overflow: TextOverflow.ellipsis),
              actions: [
                IconButton(
                  tooltip: 'Deshacer (Ctrl+Z)',
                  onPressed: _historial.isEmpty ? null : _deshacer,
                  icon: const Icon(Icons.undo),
                ),
                if (esAndroid)
                  IconButton(
                    tooltip: 'Enviar (WhatsApp, correo...)',
                    onPressed: _doc == null || _guardando ? null : () => _guardar(compartir: true),
                    icon: const Icon(Icons.share),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilledButton.icon(
                    onPressed: _doc == null || _guardando ? null : _guardar,
                    icon: _guardando
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.save_alt),
                    label: const Text('Guardar'),
                  ),
                ),
              ],
            ),
            body: Column(
              children: [
                Expanded(child: _lienzo()),
                _barraContexto(),
                _barraHerramientas(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _lienzo() {
    if (_error != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)));
    }
    if (_doc == null) return const Center(child: CircularProgressIndicator());
    final total = _doc!.pages.length;
    return LayoutBuilder(builder: (context, c) {
      final vp = Size(c.maxWidth, c.maxHeight);
      if (vp != _vp) {
        final antes = _vp;
        _vp = vp;
        if (_necesitaAjuste || antes.isEmpty) {
          _necesitaAjuste = false;
          _ajustar();
        } else {
          // Mantener centrado lo que se veía al girar el teléfono o cambiar la ventana.
          _off += Offset((vp.width - antes.width) / 2, (vp.height - antes.height) / 2);
          _programarDetalle();
        }
      }
      final cursor = switch (_herr) {
        Herramienta.lapiz || Herramienta.tapar || Herramienta.resaltar => SystemMouseCursors.precise,
        Herramienta.texto => SystemMouseCursors.text,
        Herramienta.mover => SystemMouseCursors.grab,
      };
      return Stack(
        children: [
          Positioned.fill(
            child: MouseRegion(
              cursor: cursor,
              child: Listener(
                onPointerDown: (_) {
                  _punteros++;
                  if (_punteros >= 2 && (_gesto == _Gesto.trazo || _gesto == _Gesto.rect)) {
                    setState(() {
                      _trazo = null;
                      _rectNuevo = null;
                    });
                    _gesto = _Gesto.ninguno;
                  }
                },
                onPointerUp: (_) => _punteros = math.max(0, _punteros - 1),
                onPointerCancel: (_) => _punteros = math.max(0, _punteros - 1),
                onPointerSignal: _alRueda,
                child: GestureDetector(
                  onScaleStart: _alEmpezar,
                  onScaleUpdate: _alActualizar,
                  onScaleEnd: _alTerminar,
                  onTapUp: _alTocar,
                  child: CustomPaint(
                    painter: _PaginaPainter(
                      esc: _esc,
                      off: _off,
                      tam: _tamPagina,
                      base: _imgBase,
                      detalle: _imgDetalle,
                      rectDetalle: _rectDetalle,
                      elementos: List.of(_lista),
                      sel: _sel,
                      trazo: _trazo,
                      colorTrazo: _color,
                      grosorTrazo: _grosorLapiz,
                      rectNuevo: _rectNuevo,
                      colorRect: _herr == Herramienta.tapar ? Colors.white : _color.withValues(alpha: 0.35),
                      colorSel: Theme.of(context).colorScheme.primary,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          // Zoom
          Positioned(
            right: 8,
            top: 8,
            child: Card(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Acercar',
                    onPressed: () => _zoomEn(Offset(_vp.width / 2, _vp.height / 2), 1.4),
                    icon: const Icon(Icons.zoom_in),
                  ),
                  IconButton(
                    tooltip: 'Alejar',
                    onPressed: () => _zoomEn(Offset(_vp.width / 2, _vp.height / 2), 1 / 1.4),
                    icon: const Icon(Icons.zoom_out),
                  ),
                  IconButton(
                    tooltip: 'Ver la hoja completa',
                    onPressed: () => setState(_ajustar),
                    icon: const Icon(Icons.fit_screen),
                  ),
                ],
              ),
            ),
          ),
          // Páginas
          if (total > 1)
            Positioned(
              bottom: 8,
              left: 0,
              right: 0,
              child: Center(
                child: Card(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Página anterior',
                        onPressed: _pag > 0 ? () => _irAPagina(_pag - 1) : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      TextButton(
                        onPressed: _elegirPagina,
                        child: Text('Página ${_pag + 1} de $total'),
                      ),
                      IconButton(
                        tooltip: 'Página siguiente',
                        onPressed: _pag < total - 1 ? () => _irAPagina(_pag + 1) : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _barraContexto() {
    final s = _sel;
    final colorScheme = Theme.of(context).colorScheme;
    Widget contenido;
    if (s != null) {
      final colorActual = s.color.withValues(alpha: 1);
      contenido = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!(s is Rectangulo && s.color.a >= 0.999))
            SelectorColor(actual: colorActual, alCambiar: _colorSel),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                _boton(Icons.remove, 'Más chico', () => _escalarSel(1 / 1.15)),
                _boton(Icons.add, 'Más grande', () => _escalarSel(1.15)),
                if (s is Texto) _boton(Icons.edit, 'Cambiar texto', () => _editarTexto(s)),
                if ((_doc?.pages.length ?? 1) > 1)
                  _boton(Icons.library_add, 'En todas las páginas', _copiarATodas),
                _boton(Icons.delete_outline, 'Borrar', _borrarSel),
                _boton(Icons.check, 'Listo', () => setState(() => _sel = null)),
              ],
            ),
          ),
        ],
      );
    } else if (_herr == Herramienta.lapiz) {
      contenido = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectorColor(actual: _color, alCambiar: (c) => setState(() => _color = c)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SegmentedButton<double>(
              segments: [
                for (final e in _grosoresLapiz.entries) ButtonSegment(value: e.value, label: Text(e.key)),
              ],
              selected: {_grosorLapiz},
              onSelectionChanged: (v) => setState(() => _grosorLapiz = v.first),
            ),
          ),
          const _Ayuda('Firma o dibuja con un dedo. Con dos dedos amplías y mueves la hoja.'),
        ],
      );
    } else if (_herr == Herramienta.texto || _herr == Herramienta.resaltar) {
      contenido = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectorColor(actual: _color, alCambiar: (c) => setState(() => _color = c)),
          _Ayuda(_herr == Herramienta.texto
              ? 'Toca la hoja donde quieres escribir.'
              : 'Arrastra sobre lo que quieres resaltar.'),
        ],
      );
    } else if (_herr == Herramienta.tapar) {
      contenido = const _Ayuda('Arrastra un recuadro blanco encima de lo que quieres tapar.');
    } else {
      contenido = const _Ayuda('Toca algo para moverlo, cambiarle el tamaño (esquina) o el color.');
    }
    return Material(
      color: colorScheme.surfaceContainerLow,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 150),
        child: Padding(padding: const EdgeInsets.only(top: 4), child: contenido),
      ),
    );
  }

  Widget _boton(IconData i, String texto, VoidCallback f) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: OutlinedButton.icon(onPressed: f, icon: Icon(i, size: 20), label: Text(texto)),
      );

  Widget _barraHerramientas() {
    Widget h(Herramienta x, IconData i, String t) => _Herr(
          icono: i,
          texto: t,
          activa: _herr == x,
          onTap: () => setState(() {
            _herr = x;
            _sesion = null;
            if (x != Herramienta.mover && x != Herramienta.texto) _sel = null;
          }),
        );
    return Material(
      elevation: 6,
      child: SafeArea(
        top: false,
        child: LayoutBuilder(builder: (context, c) {
          final botones = [
            h(Herramienta.mover, Icons.pan_tool_alt_outlined, 'Mover'),
            _Herr(icono: Icons.draw, texto: 'Firma', activa: false, destacada: true, onTap: _ponerFirma),
            h(Herramienta.lapiz, Icons.edit, 'Lápiz'),
            h(Herramienta.texto, Icons.text_fields, 'Texto'),
            h(Herramienta.tapar, Icons.format_color_reset_outlined, 'Tapar'),
            h(Herramienta.resaltar, Icons.highlight, 'Resaltar'),
          ];
          if (c.maxWidth >= botones.length * 62) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Row(children: [for (final b in botones) Expanded(child: b)]),
              ),
            );
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [for (final b in botones) SizedBox(width: 72, child: b)]),
          );
        }),
      ),
    );
  }
}

class _Ayuda extends StatelessWidget {
  final String texto;
  const _Ayuda(this.texto);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
        child: Text(texto, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      );
}

class _Herr extends StatelessWidget {
  final IconData icono;
  final String texto;
  final bool activa;
  final bool destacada;
  final VoidCallback onTap;
  const _Herr({required this.icono, required this.texto, required this.activa, required this.onTap, this.destacada = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fondo = destacada ? cs.primary : (activa ? cs.secondaryContainer : Colors.transparent);
    final frente = destacada ? cs.onPrimary : (activa ? cs.onSecondaryContainer : cs.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Material(
        color: fondo,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icono, color: frente),
                const SizedBox(height: 2),
                Text(texto, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontSize: 12, color: frente)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaginaPainter extends CustomPainter {
  final double esc;
  final Offset off;
  final Size tam;
  final ui.Image? base, detalle;
  final Rect rectDetalle;
  final List<Elemento> elementos;
  final Elemento? sel;
  final List<Offset>? trazo;
  final Color colorTrazo;
  final double grosorTrazo;
  final Rect? rectNuevo;
  final Color colorRect;
  final Color colorSel;

  _PaginaPainter({
    required this.esc,
    required this.off,
    required this.tam,
    required this.base,
    required this.detalle,
    required this.rectDetalle,
    required this.elementos,
    required this.sel,
    required this.trazo,
    required this.colorTrazo,
    required this.grosorTrazo,
    required this.rectNuevo,
    required this.colorRect,
    required this.colorSel,
  });

  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = const Color(0xFF8A8F98));
    c.save();
    c.translate(off.dx, off.dy);
    c.scale(esc);
    final pr = Offset.zero & tam;
    c.drawRect(pr.shift(Offset(0, 2 / esc)),
        Paint()
          ..color = const Color(0x66000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 / esc));
    c.drawRect(pr, Paint()..color = Colors.white);
    final pi = Paint()..filterQuality = FilterQuality.medium;
    if (base != null) {
      c.drawImageRect(base!, Offset.zero & Size(base!.width.toDouble(), base!.height.toDouble()), pr, pi);
    }
    if (detalle != null) {
      c.drawImageRect(detalle!, Offset.zero & Size(detalle!.width.toDouble(), detalle!.height.toDouble()),
          rectDetalle, pi);
    }
    c.save();
    c.clipRect(pr);
    for (final e in elementos) {
      pintarElemento(c, e);
    }
    if (trazo != null) pintarTrazo(c, trazo!, colorTrazo, grosorTrazo);
    if (rectNuevo != null) {
      c.drawRect(rectNuevo!, Paint()..color = colorRect);
      c.drawRect(
          rectNuevo!,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1 / esc
            ..color = Colors.black45);
    }
    c.restore();
    if (sel != null) {
      final b = sel!.caja.inflate(5 / esc);
      c.drawRect(
          b,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 / esc
            ..color = colorSel);
      c.drawCircle(b.bottomRight, 11 / esc, Paint()..color = Colors.white);
      c.drawCircle(b.bottomRight, 8 / esc, Paint()..color = colorSel);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
