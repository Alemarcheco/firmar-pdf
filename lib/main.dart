import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'editor.dart';
import 'firmas.dart';

final _navegador = GlobalKey<NavigatorState>();

/// Canal con Android para recibir PDFs abiertos desde otras apps
/// ("Abrir con" en WhatsApp, el correo, Archivos...).
const _canal = MethodChannel('firmar_pdf/archivos');

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  runApp(FirmarPdfApp(archivoInicial: args.isNotEmpty ? args.first : null));
}

class FirmarPdfApp extends StatelessWidget {
  final String? archivoInicial;
  const FirmarPdfApp({super.key, this.archivoInicial});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Firmar PDF',
      navigatorKey: _navegador,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1D4ED8),
        useMaterial3: true,
      ),
      home: Inicio(archivoInicial: archivoInicial),
    );
  }
}

class Inicio extends StatefulWidget {
  final String? archivoInicial;
  const Inicio({super.key, this.archivoInicial});

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  bool get _esAndroid => !kIsWeb && Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _archivoDeFuera());
  }

  Future<void> _archivoDeFuera() async {
    final ruta = widget.archivoInicial;
    if (ruta != null && !kIsWeb) {
      final f = File(ruta);
      if (await f.exists()) {
        _abrirEditor(await f.readAsBytes(), f.uri.pathSegments.last);
      }
    }
    if (_esAndroid) {
      _canal.setMethodCallHandler((call) async {
        if (call.method == 'abrir') _desdeAndroid(call.arguments);
      });
      try {
        _desdeAndroid(await _canal.invokeMethod('pdfInicial'));
      } catch (_) {}
    }
  }

  void _desdeAndroid(dynamic a) {
    if (a is! Map) return;
    final bytes = a['bytes'];
    if (bytes is! Uint8List) return;
    _abrirEditor(bytes, (a['nombre'] as String?) ?? 'documento.pdf');
  }

  void _abrirEditor(Uint8List bytes, String nombre) {
    final nav = _navegador.currentState;
    if (nav == null) return;
    nav.popUntil((r) => r.isFirst);
    nav.push(MaterialPageRoute(builder: (_) => Editor(bytes: bytes, nombre: nombre)));
  }

  Future<void> _elegir() async {
    final r = await FilePicker.pickFile(
      dialogTitle: 'Escoge el PDF',
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (r == null) return;
    final bytes = await r.readAsBytes();
    _abrirEditor(bytes, r.name);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.draw, size: 88, color: cs.primary),
                  const SizedBox(height: 8),
                  Text('Firmar PDF',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    'Firma, escribe, tapa o resalta encima de cualquier PDF y guárdalo. Sin imprimir ni escanear.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      textStyle: const TextStyle(fontSize: 18),
                    ),
                    onPressed: _elegir,
                    icon: const Icon(Icons.file_open),
                    label: const Text('Abrir PDF'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                    onPressed: () => mostrarFirmas(context, soloAdministrar: true),
                    icon: const Icon(Icons.gesture),
                    label: const Text('Mis firmas'),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _esAndroid
                        ? 'También puedes abrir un PDF desde WhatsApp, el correo o Archivos con "Abrir con" → Firmar PDF.'
                        : 'También puedes abrir un PDF con clic derecho → Abrir con → Firmar PDF.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
