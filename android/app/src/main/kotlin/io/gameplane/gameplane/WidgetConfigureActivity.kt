package io.gameplane.gameplane

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Configuration screen of the widget (panel, then server or "My servers").
 * The screen itself is written in Dart (the shared code; `widget_setup.dart`):
 * this activity only hosts it and answers one call, [openApp], for the
 * "Sign in first" state. Backing out leaves the result cancelled, so the
 * system does not add the widget.
 */
class WidgetConfigureActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "openApp") {
                    startActivity(
                        Intent(this, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                    )
                    finish()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    private companion object {
        const val CHANNEL = "io.gameplane.gameplane/widget_setup"
    }
}
