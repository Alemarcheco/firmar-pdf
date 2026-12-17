# Firmar PDF

Programa para firmar y editar PDF sin imprimir ni escanear. Android y Windows, sin depender del navegador.

- Abrir cualquier PDF (también con "Abrir con" desde WhatsApp, correo o el Explorador de Windows).
- Ampliar la hoja con dos dedos (o Ctrl + rueda del ratón) y firmar con el dedo o el ratón.
- Firmas guardadas para reusar, en el color que quieras; moverlas, cambiarles el tamaño y el color.
- Lápiz libre, texto (nombre, fecha de hoy, ✓, X), tapar con blanco y resaltar.
- Copiar una firma o rúbrica en todas las páginas.
- Guardar el PDF firmado (el contenido original queda igual, sin rasterizar). En Android también "Enviar".

Cada push compila en GitHub Actions y publica un Release con:
- `FirmarPDF.apk` (Android)
- `FirmarPDF-Instalador.exe` (Windows 10/11, sin permisos de administrador)
- `FirmarPDF-Portatil.zip` (Windows, sin instalar)

Hecho con Flutter: pdfrx (PDFium) para ver las páginas y syncfusion_flutter_pdf para escribir sobre el PDF.
