package com.syncpulse.syncpulse

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingAuthLink: String? = null
    private var authLinkChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingAuthLink = intent?.data?.toString()?.takeIf { it.startsWith("syncpulse://") }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = intent.data?.toString()?.takeIf { it.startsWith("syncpulse://") }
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
            SyncPulseWidgetProvider.CHANNEL_NAME
        ).setMethodCallHandler { call, result ->
            if (call.method == "updateWidget") {
                val databaseName = call.argument<String>("databaseName")
                SyncPulseWidgetProvider.saveActiveDatabase(this, databaseName)
                SyncPulseWidgetProvider.triggerUpdate(this)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        // Email-verification deep links (syncpulse://auth/callback).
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
    const val CHANNEL_NAME = "syncpulse/auth_link"
}
