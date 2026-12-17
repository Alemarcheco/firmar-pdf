package com.alemarcheco.firmar_pdf

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Recibe los PDF que se abren o comparten desde otras apps y se los pasa a Flutter. */
class MainActivity : FlutterActivity() {
    private var canal: MethodChannel? = null
    private var pendiente: Intent? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendiente = intent
        canal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "firmar_pdf/archivos").also { c ->
            c.setMethodCallHandler { call, result ->
                if (call.method == "pdfInicial") {
                    val i = pendiente
                    pendiente = null
                    result.success(i?.let { leer(it) })
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        leer(intent)?.let { canal?.invokeMethod("abrir", it) }
    }

    private fun uriDe(intent: Intent): Uri? = when (intent.action) {
        Intent.ACTION_VIEW -> intent.data
        Intent.ACTION_SEND ->
            if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            else @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_STREAM)
        else -> null
    }

    private fun leer(intent: Intent): Map<String, Any>? {
        val uri = uriDe(intent) ?: return null
        return try {
            val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
            mapOf("bytes" to bytes, "nombre" to nombreDe(uri))
        } catch (e: Exception) {
            null
        }
    }

    private fun nombreDe(uri: Uri): String {
        var nombre: String? = null
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) nombre = c.getString(0)
            }
        } catch (_: Exception) {}
        if (nombre.isNullOrBlank()) nombre = uri.lastPathSegment?.substringAfterLast('/')
        if (nombre.isNullOrBlank()) nombre = "documento.pdf"
        if (!nombre!!.lowercase().endsWith(".pdf")) nombre += ".pdf"
        return nombre!!
    }
}
