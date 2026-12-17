import 'package:shared_preferences/shared_preferences.dart';

import 'model.dart';

/// Guarda en el equipo las firmas y los textos usados (nombre, cédula...).
class Almacen {
  static const _kFirmas = 'firmas';
  static const _kTextos = 'textos_recientes';

  static Future<List<FirmaGuardada>> firmas() async {
    final p = await SharedPreferences.getInstance();
    final l = p.getStringList(_kFirmas) ?? [];
    final r = <FirmaGuardada>[];
    for (final s in l) {
      try {
        r.add(FirmaGuardada.decodificar(s));
      } catch (_) {}
    }
    return r;
  }

  static Future<void> guardarFirmas(List<FirmaGuardada> f) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kFirmas, f.map((e) => e.codificar()).toList());
  }

  static Future<void> agregarFirma(FirmaGuardada f) async {
    final l = await firmas();
    l.insert(0, f);
    await guardarFirmas(l);
  }

  static Future<List<String>> textosRecientes() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kTextos) ?? [];
  }

  static Future<void> recordarTexto(String t) async {
    t = t.trim();
    if (t.isEmpty || t.length > 60) return;
    final p = await SharedPreferences.getInstance();
    final l = p.getStringList(_kTextos) ?? [];
    l.remove(t);
    l.insert(0, t);
    await p.setStringList(_kTextos, l.take(8).toList());
  }
}
