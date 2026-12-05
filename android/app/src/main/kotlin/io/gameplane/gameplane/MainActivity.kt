package io.gameplane.gameplane

import android.app.Activity
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Intent
import android.os.Build
import android.os.PersistableBundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.UUID

class MainActivity : FlutterFragmentActivity() {
    /** A save waiting for the system "Save as" screen: the file to copy and who asked. */
    private class PendingSave(val path: String, val result: MethodChannel.Result)

    private var pendingSave: PendingSave? = null

    /** The label of the last secret put on the clipboard, to clear only that one. */
    private var secretLabel: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PRIVACY_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // App lock on: hide the window from the app switcher and screenshots.
                    "setSecure" -> {
                        if (call.arguments == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    // A secret on the clipboard, marked sensitive so the system
                    // does not show it in its copy preview.
                    "copySensitive" -> {
                        val text = call.arguments as? String
                        if (text == null) {
                            result.error("args", "text expected", null)
                        } else {
                            copySensitive(text)
                            result.success(null)
                        }
                    }
                    // Clears the clipboard if it still holds the last secret.
                    "clearSensitive" -> {
                        clearSensitive()
                        result.success(null)
                    }
                    // The system "Save as" screen for a downloaded file.
                    "saveDocument" -> saveDocument(call.arguments as? Map<*, *>, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun copySensitive(text: String) {
        val clipboard = getSystemService(ClipboardManager::class.java) ?: return
        val label = "gameplane-" + UUID.randomUUID().toString()
        val clip = ClipData.newPlainText(label, text)
        clip.description.extras = PersistableBundle().apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
            } else {
                putBoolean("android.content.extra.IS_SENSITIVE", true)
            }
        }
        clipboard.setPrimaryClip(clip)
        secretLabel = label
    }

    private fun clearSensitive() {
        val clipboard = getSystemService(ClipboardManager::class.java) ?: return
        val label = secretLabel ?: return
        // In the background the description may not be readable: then the
        // clipboard is left as it is.
        val current = clipboard.primaryClipDescription?.label?.toString() ?: return
        if (current != label) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            clipboard.clearPrimaryClip()
        } else {
            clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
        }
        secretLabel = null
    }

    private fun saveDocument(args: Map<*, *>?, result: MethodChannel.Result) {
        val path = args?.get("path") as? String
        val name = args?.get("name") as? String ?: "download"
        val mime = args?.get("mime") as? String ?: "application/octet-stream"
        if (path == null) {
            result.error("args", "path expected", null)
            return
        }
        if (pendingSave != null) {
            result.error("busy", "a save is already open", null)
            return
        }
        pendingSave = PendingSave(path, result)
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mime)
            .putExtra(Intent.EXTRA_TITLE, name)
        @Suppress("DEPRECATION")
        startActivityForResult(intent, SAVE_REQUEST)
    }

    @Deprecated("Still the way to get the result of the save screen here.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_REQUEST) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val pending = pendingSave ?: return
        pendingSave = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending.result.success(null)
            return
        }
        Thread {
            try {
                val out = contentResolver.openOutputStream(uri)
                    ?: throw IOException("cannot open the chosen file")
                out.use { sink -> File(pending.path).inputStream().use { it.copyTo(sink) } }
                runOnUiThread { pending.result.success(uri.toString()) }
            } catch (e: Exception) {
                runOnUiThread { pending.result.error("io", e.message, null) }
            }
        }.start()
    }

    private companion object {
        const val PRIVACY_CHANNEL = "io.gameplane.gameplane/privacy"
        const val SAVE_REQUEST = 4701
    }
}
