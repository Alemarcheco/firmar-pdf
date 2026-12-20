# Ventilador

App Android (Flutter) que simula el sonido de un ventilador. El sonido se genera en el
teléfono (ruido filtrado + paso de aspas + zumbido del motor), así que no necesita internet.

- 6 tipos: de pie, de techo, de caja, torre, aire acondicionado y de PC
- 3 velocidades, oscilación y zumbido del motor
- Temporizador para apagarse solo (baja el volumen poco a poco)
- Sigue sonando con la pantalla apagada (control desde la notificación)

El APK lo compila GitHub Actions (`.github/workflows/compilar.yml`).
