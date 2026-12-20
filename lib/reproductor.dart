import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';


/// Lleva el estado de la app: qué ventilador suena, a qué velocidad,
/// el volumen y el temporizador.
class Reproductor extends ChangeNotifier {
  final AudioPlayer _jugador = AudioPlayer();
  SharedPreferences? _prefs;
  Directory? _carpeta;

  int velocidad = 2;
  bool oscila = false;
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

  /// Nombre del sonido grabado que corresponde a los ajustes actuales.
  String get clave => 'v$velocidad${oscila ? '_osc' : ''}';

  Future<void> iniciar() async {
    _prefs = await SharedPreferences.getInstance();
    final p = _prefs!;
    velocidad = p.getInt('velocidad') ?? 2;
    oscila = p.getBool('oscila') ?? false;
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
    p.setInt('velocidad', velocidad);
    p.setBool('oscila', oscila);
    p.setDouble('volumen', volumen);
    p.setInt('temporizador', minutosTemporizador);
  }

  /// Copia el sonido grabado a un archivo (así suena también en segundo plano).
  Future<String> _archivo(String clave) async {
    final carpeta = _carpeta ?? await getTemporaryDirectory();
    final f = File('${carpeta.path}/ventilador-real-1-$clave.wav');
    if (!await f.exists()) {
      final datos = await rootBundle.load('assets/sonidos/$clave.wav');
      await f.writeAsBytes(datos.buffer.asUint8List(), flush: true);
    }
    return f.path;
  }

  Future<void> _cargar() async {
    final c = clave;
    if (_claveCargada == c) return;
    final pedido = ++_pedido;
    final ruta = await _archivo(c);
    if (pedido != _pedido) return; // otro cambio llegó mientras se generaba
    await _jugador.setAudioSource(
      AudioSource.file(
        ruta,
        tag: MediaItem(
          id: c,
          title: 'Ventilador',
          album: 'Velocidad $velocidad${oscila ? ' · oscilando' : ''}',
          artist: 'Ventilador',
        ),
      ),
    );
    await _jugador.setLoopMode(LoopMode.one);
    _claveCargada = c;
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
      unawaited(_archivo(clave));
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

  void cambiarVelocidad(int v) {
    if (v == velocidad) return;
    velocidad = v;
    _cambiarSonido();
  }

  void cambiarOscila(bool v) {
    oscila = v;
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
