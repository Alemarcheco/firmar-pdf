import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'aspas.dart';
import 'reproductor.dart';
import 'sonido.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.alemarcheco.ventilador.audio',
    androidNotificationChannelName: 'Sonido del ventilador',
    androidNotificationOngoing: true,
  );
  final sesion = await AudioSession.instance;
  await sesion.configure(const AudioSessionConfiguration.music());

  final reproductor = Reproductor();
  await reproductor.iniciar();
  runApp(AppVentilador(reproductor: reproductor));
}

const _azulNoche = Color(0xFF0E1A2B);
const _celeste = Color(0xFF6FC3FF);

class AppVentilador extends StatelessWidget {
  const AppVentilador({super.key, required this.reproductor});
  final Reproductor reproductor;

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
    return MaterialApp(
      title: 'Ventilador',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _celeste,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: _azulNoche,
        useMaterial3: true,
      ),
      home: PantallaPrincipal(r: reproductor),
    );
  }
}

class PantallaPrincipal extends StatelessWidget {
  const PantallaPrincipal({super.key, required this.r});
  final Reproductor r;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        final tema = Theme.of(context);
        return Scaffold(
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF16263D), _azulNoche, Color(0xFF070D17)],
              ),
            ),
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  Row(
                    children: [
                      Text('Ventilador',
                          style: tema.textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (r.restante != null) _ChipReloj(restante: r.restante!),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: GestureDetector(
                      onTap: r.alternar,
                      child: SizedBox(
                        width: 270,
                        height: 270,
                        child: Aspas(
                          girando: r.encendido,
                          velocidad: r.velocidad,
                          tipo: r.tipo,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(child: _BotonEncender(r: r)),
                  const SizedBox(height: 24),
                  _Titulo('Velocidad'),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 1, label: Text('1  Baja')),
                      ButtonSegment(value: 2, label: Text('2  Media')),
                      ButtonSegment(value: 3, label: Text('3  Alta')),
                    ],
                    selected: {r.velocidad},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => r.cambiarVelocidad(s.first),
                  ),
                  const SizedBox(height: 20),
                  _Titulo('Tipo de ventilador'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final t in TipoVentilador.values)
                        ChoiceChip(
                          label: Text(t.nombre),
                          selected: r.tipo == t,
                          onSelected: (_) => r.cambiarTipo(t),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 4),
                    child: Text(r.tipo.detalle,
                        style: tema.textTheme.bodySmall
                            ?.copyWith(color: Colors.white60)),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Oscilación'),
                    subtitle: const Text('El aire va y viene de lado a lado'),
                    value: r.oscila,
                    onChanged: r.cambiarOscila,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Zumbido del motor'),
                    subtitle: const Text('El ronroneo eléctrico de fondo'),
                    value: r.motor,
                    onChanged: r.cambiarMotor,
                  ),
                  const SizedBox(height: 8),
                  _Titulo('Volumen'),
                  Row(
                    children: [
                      const Icon(Icons.volume_down, color: Colors.white60),
                      Expanded(
                        child: Slider(
                          value: r.volumen,
                          onChanged: r.cambiarVolumen,
                          onChangeEnd: (_) => r.guardarVolumen(),
                        ),
                      ),
                      const Icon(Icons.volume_up, color: Colors.white60),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _Titulo('Apagar solo'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in const [0, 15, 30, 60, 120, 240, 480])
                        ChoiceChip(
                          label: Text(_textoMinutos(m)),
                          selected: r.minutosTemporizador == m,
                          onSelected: (_) => r.cambiarTemporizador(m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Sigue sonando con la pantalla apagada. Puedes pausarlo '
                    'desde la notificación.',
                    style: tema.textTheme.bodySmall
                        ?.copyWith(color: Colors.white38),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

String _textoMinutos(int m) {
  if (m == 0) return 'Nunca';
  if (m < 60) return '$m min';
  return '${m ~/ 60} h';
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(texto,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: _celeste, fontWeight: FontWeight.w600, letterSpacing: .3)),
      );
}

class _BotonEncender extends StatelessWidget {
  const _BotonEncender({required this.r});
  final Reproductor r;

  @override
  Widget build(BuildContext context) {
    final on = r.encendido;
    return SizedBox(
      width: 200,
      height: 56,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: on ? _celeste : Colors.white12,
          foregroundColor: on ? _azulNoche : Colors.white,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        onPressed: r.alternar,
        icon: r.preparando && on
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: on ? _azulNoche : Colors.white),
              )
            : const Icon(Icons.power_settings_new),
        label: Text(on ? 'Apagar' : 'Encender'),
      ),
    );
  }
}

class _ChipReloj extends StatelessWidget {
  const _ChipReloj({required this.restante});
  final Duration restante;

  @override
  Widget build(BuildContext context) {
    final h = restante.inHours;
    final m = restante.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = restante.inSeconds.remainder(60).toString().padLeft(2, '0');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white10,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bedtime_outlined, size: 16, color: _celeste),
          const SizedBox(width: 6),
          Text(h > 0 ? '$h:$m:$s' : '$m:$s',
              style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}
