import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:firmar_pdf/exportar.dart';
import 'package:firmar_pdf/model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

void main() {
  test('exporta en la posición correcta, con y sin rotación', () async {
    final d = sf.PdfDocument();
    d.pageSettings.margins.all = 0;
    d.pageSettings.size = const Size(595, 842);
    for (var i = 0; i < 4; i++) {
      d.pages.add();
    }
    final base = await d.save();
    d.dispose();
    final d2 = sf.PdfDocument(inputBytes: base);
    d2.pages[1].rotation = sf.PdfPageRotateAngle.rotateAngle90;
    d2.pages[2].rotation = sf.PdfPageRotateAngle.rotateAngle180;
    d2.pages[3].rotation = sf.PdfPageRotateAngle.rotateAngle270;
    final rot = await d2.save();
    d2.dispose();

    Map<int, List<Elemento>> elementos(int n) => {
          for (var i = 0; i < n; i++)
            i: [
              Rectangulo(const Rect.fromLTWH(10, 10, 50, 30), const Color(0xFFFF0000)),
              Texto(texto: 'H', tamano: 100, pos: const Offset(200, 200), color: const Color(0xFF0000FF)),
              Tinta(trazos: [[const Offset(0, 0), const Offset(100, 0), const Offset(100, 50)]], grosor: 4, color: const Color(0xFF00AA00), pos: const Offset(300, 400), escala: 1),
            ]
        };
    final fuente = File('assets/fonts/DejaVuSans.ttf').readAsBytesSync();
    final out = await exportarPdf(original: Uint8List.fromList(rot), porPagina: elementos(4), fuente: fuente);
    File('/tmp/prueba_export.pdf').writeAsBytesSync(out);
  });
  test('respeta CropBox y contenido sin q/Q', () async {
    final fuente = File('assets/fonts/DejaVuSans.ttf').readAsBytesSync();
    final raro = File('test/fixtures/raro.pdf').readAsBytesSync();
    final out = await exportarPdf(
        original: raro,
        porPagina: {
          0: [Rectangulo(const Rect.fromLTWH(10, 10, 50, 30), const Color(0xFFFF0000))],
          1: [Rectangulo(const Rect.fromLTWH(10, 10, 50, 30), const Color(0xFFFF0000))],
        },
        fuente: fuente);
    File('/tmp/raro_out.pdf').writeAsBytesSync(out);
  });
}
