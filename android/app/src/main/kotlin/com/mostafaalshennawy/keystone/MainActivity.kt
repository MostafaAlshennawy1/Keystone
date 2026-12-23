package com.mostafaalshennawy.keystone

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingAuthLink: String? = null
    private var authLinkChannel: MethodChannel? = null

    private fun extractAuthLink(intent: Intent?): String? {
        val raw = intent?.data?.toString() ?: return null
        return raw.takeIf {
            it.startsWith("keystone://") || it.startsWith("syncpulse://")
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingAuthLink = extractAuthLink(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = extractAuthLink(intent)
        if (link != null) {
            pendingAuthLink = link
            authLinkChannel?.invokeMethod("onAuthLink", link)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Home-screen widget updates.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            KeystoneWidgetProvider.CHANNEL_NAME
        ).setMethodCallHandler { call, result ->
            if (call.method == "updateWidget") {
                val databaseName = call.argument<String>("databaseName")
                KeystoneWidgetProvider.saveActiveDatabase(this, databaseName)
                KeystoneWidgetProvider.triggerUpdate(this)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        // Email-verification deep links (keystone://auth/callback; legacy syncpulse:// supported).
        authLinkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AuthDeepLinkService.CHANNEL_NAME
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "getInitialLink") {
                    result.success(pendingAuthLink)
                    pendingAuthLink = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }
}

/** Channel constants shared with the Dart AuthDeepLinkService. */
object AuthDeepLinkService {
    const val CHANNEL_NAME = "keystone/auth_link"
}
