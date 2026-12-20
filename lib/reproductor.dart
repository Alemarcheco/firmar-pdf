import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sonido.dart';

/// Lleva el estado de la app: qué ventilador suena, a qué velocidad,
/// el volumen y el temporizador.
class Reproductor extends ChangeNotifier {
  final AudioPlayer _jugador = AudioPlayer();
  SharedPreferences? _prefs;
  Directory? _carpeta;

  TipoVentilador tipo = TipoVentilador.pie;
  int velocidad = 2;
  bool oscila = false;
  bool motor = true;
  double volumen = 0.8;

  bool encendido = false;
  bool preparando = false;

  /// Minutos elegidos en el temporizador (0 = sin temporizador).
  int minutosTemporizador = 0;
  Duration? restante;
  Timer? _reloj;
  double _fundidoSalida = 1;

  String? _claveCargada;
  int _pedido = 0;

  AjustesSonido get ajustes =>
      AjustesSonido(tipo: tipo, velocidad: velocidad, oscila: oscila, motor: motor);

  Future<void> iniciar() async {
    _prefs = await SharedPreferences.getInstance();
    final p = _prefs!;
    tipo = TipoVentilador.values.firstWhere(
      (t) => t.name == p.getString('tipo'),
      orElse: () => TipoVentilador.pie,
    );
    velocidad = p.getInt('velocidad') ?? 2;
    oscila = p.getBool('oscila') ?? false;
    motor = p.getBool('motor') ?? true;
    volumen = p.getDouble('volumen') ?? 0.8;
    minutosTemporizador = p.getInt('temporizador') ?? 0;
    _carpeta = await getTemporaryDirectory();

    // Si se pausa desde la notificación o los auriculares, reflejarlo.
    _jugador.playingStream.listen((sonando) {
      if (!sonando && encendido && !preparando) {
        encendido = false;
        _pararReloj();
        notifyListeners();
      } else if (sonando && !encendido) {
        encendido = true;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void _guardar() {
    final p = _prefs;
    if (p == null) return;
    p.setString('tipo', tipo.name);
    p.setInt('velocidad', velocidad);
    p.setBool('oscila', oscila);
    p.setBool('motor', motor);
    p.setDouble('volumen', volumen);
    p.setInt('temporizador', minutosTemporizador);
  }

  Future<String> _archivo(AjustesSonido a) async {
    final carpeta = _carpeta ?? await getTemporaryDirectory();
    final f = File('${carpeta.path}/ventilador-v1-${a.clave}.wav');
    if (!await f.exists()) {
      final bytes = await compute(generarWav, a);
      await f.writeAsBytes(bytes, flush: true);
    }
    return f.path;
  }

  Future<void> _cargar() async {
    final a = ajustes;
    if (_claveCargada == a.clave) return;
    final pedido = ++_pedido;
    final ruta = await _archivo(a);
    if (pedido != _pedido) return; // otro cambio llegó mientras se generaba
    await _jugador.setAudioSource(
      AudioSource.file(
        ruta,
        tag: MediaItem(
          id: a.clave,
          title: 'Ventilador ${tipo.nombre.toLowerCase()}',
          album: 'Velocidad $velocidad',
          artist: 'Ventilador',
        ),
      ),
    );
    await _jugador.setLoopMode(LoopMode.one);
    _claveCargada = a.clave;
  }

  Future<void> _aplicarVolumen() => _jugador.setVolume(volumen * _fundidoSalida);

  Future<void> encender() async {
    if (preparando) return;
    preparando = true;
    encendido = true;
    _fundidoSalida = 1;
    notifyListeners();
    try {
      await _cargar();
      await _aplicarVolumen();
      unawaited(_jugador.play());
      _arrancarReloj();
    } finally {
      preparando = false;
      notifyListeners();
    }
  }

  Future<void> apagar() async {
    encendido = false;
    _pararReloj();
    notifyListeners();
    await _jugador.pause();
  }

  Future<void> alternar() => encendido ? apagar() : encender();

  /// Cambia el sonido mientras suena, con un fundido corto.
  Future<void> _cambiarSonido() async {
    _guardar();
    notifyListeners();
    if (!encendido) {
      // Dejarlo preparado para que arranque al instante.
      unawaited(_archivo(ajustes));
      return;
    }
    preparando = true;
    notifyListeners();
    try {
      for (var v = 1.0; v > 0.05; v -= 0.2) {
        await _jugador.setVolume(volumen * _fundidoSalida * v);
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      await _cargar();
      await _jugador.setVolume(0);
      unawaited(_jugador.play());
      for (var v = 0.2; v <= 1.0; v += 0.2) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await _jugador.setVolume(volumen * _fundidoSalida * v);
      }
      await _aplicarVolumen();
    } finally {
      preparando = false;
      notifyListeners();
    }
  }

  void cambiarTipo(TipoVentilador t) {
    if (t == tipo) return;
    tipo = t;
    _cambiarSonido();
  }

  void cambiarVelocidad(int v) {
    if (v == velocidad) return;
    velocidad = v;
    _cambiarSonido();
  }

  void cambiarOscila(bool v) {
    oscila = v;
    _cambiarSonido();
  }

  void cambiarMotor(bool v) {
    motor = v;
    _cambiarSonido();
  }

  void cambiarVolumen(double v) {
    volumen = v;
    _aplicarVolumen();
    notifyListeners();
  }

  void guardarVolumen() => _guardar();

  void cambiarTemporizador(int minutos) {
    minutosTemporizador = minutos;
    _guardar();
    _fundidoSalida = 1;
    _aplicarVolumen();
    if (encendido) {
      _arrancarReloj();
    } else {
      restante = null;
    }
    notifyListeners();
  }

  void _arrancarReloj() {
    _reloj?.cancel();
    if (minutosTemporizador <= 0) {
      restante = null;
      return;
    }
    final fin = DateTime.now().add(Duration(minutes: minutosTemporizador));
    restante = Duration(minutes: minutosTemporizador);
    _reloj = Timer.periodic(const Duration(seconds: 1), (_) {
      final queda = fin.difference(DateTime.now());
      if (queda <= Duration.zero) {
        _fundidoSalida = 1;
        apagar();
        _aplicarVolumen();
        return;
      }
      restante = queda;
      // El último minuto baja el volumen poco a poco.
      if (queda.inSeconds < 60) {
        _fundidoSalida = queda.inMilliseconds / 60000;
        _aplicarVolumen();
      }
      notifyListeners();
    });
  }

  void _pararReloj() {
    _reloj?.cancel();
    _reloj = null;
    restante = null;
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _jugador.dispose();
    super.dispose();
  }
}
