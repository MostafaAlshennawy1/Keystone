package com.mostafaalshennawy.keystone

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var pendingAuthLink: String? = null
    private var pendingWidgetRoute: String? = null
    private var pendingWidgetFocusMinutes: Int? = null
    private var authLinkChannel: MethodChannel? = null
    private var widgetChannel: MethodChannel? = null
    private var audioPlayer: KeystoneAudioPlayer? = null

    private fun extractAuthLink(intent: Intent?): String? {
        val raw = intent?.data?.toString() ?: return null
        return raw.takeIf {
            it.startsWith("keystone://") || it.startsWith("syncpulse://")
        }
    }

    private fun extractWidgetRoute(intent: Intent?): String? {
        return intent?.getStringExtra(KeystoneWidgetUpdater.EXTRA_WIDGET_ROUTE)
    }

    private fun extractWidgetFocusMinutes(intent: Intent?): Int? {
        if (intent == null || !intent.hasExtra(KeystoneWidgetUpdater.EXTRA_FOCUS_MINUTES)) {
            return null
        }
        val value = intent.getIntExtra(KeystoneWidgetUpdater.EXTRA_FOCUS_MINUTES, -1)
        return if (value > 0) value else null
    }

    private fun widgetPayload(route: String, focusMinutes: Int?): Map<String, Any?> = mapOf(
        "route" to route,
        "focusMinutes" to focusMinutes
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        audioPlayer = KeystoneAudioPlayer(this)
        pendingAuthLink = extractAuthLink(intent)
        pendingWidgetRoute = extractWidgetRoute(intent)
        pendingWidgetFocusMinutes = extractWidgetFocusMinutes(intent)
    }

    override fun onDestroy() {
        audioPlayer?.dispose()
        audioPlayer = null
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = extractAuthLink(intent)
        if (link != null) {
            pendingAuthLink = link
            authLinkChannel?.invokeMethod("onAuthLink", link)
        }
        val widgetRoute = extractWidgetRoute(intent)
        if (widgetRoute != null) {
            val focusMins = extractWidgetFocusMinutes(intent)
            pendingWidgetRoute = widgetRoute
            pendingWidgetFocusMinutes = focusMins
            widgetChannel?.invokeMethod("onWidgetRoute", widgetPayload(widgetRoute, focusMins))
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Native WAV audio engine (AudioTrack + AudioFocus, zero external packages).
        MethodChannel(messenger, KeystoneAudioPlayer.CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                val player = audioPlayer ?: KeystoneAudioPlayer(this).also { audioPlayer = it }
                when (call.method) {
                    "playWav" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val volume = call.argument<Double>("volume") ?: 1.0
                        if (bytes != null) player.playWav(bytes, volume)
                        result.success(null)
                    }
                    "startAmbientLoop" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val volume = call.argument<Double>("volume") ?: 0.25
                        if (bytes != null) player.startAmbientLoop(bytes, volume)
                        result.success(null)
                    }
                    "stopAmbient" -> {
                        player.stopAmbient()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // Native PBKDF2-HMAC-SHA256 + AES-256-GCM backup crypto (zero external packages).
        MethodChannel(messenger, KeystoneCryptoHelper.CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "encrypt" -> {
                            val plain = call.argument<String>("plainText") ?: ""
                            val pass = call.argument<String>("passphrase") ?: ""
                            result.success(KeystoneCryptoHelper.encrypt(plain, pass))
                        }
                        "decrypt" -> {
                            val env = call.argument<String>("envelopeJson") ?: ""
                            val pass = call.argument<String>("passphrase") ?: ""
                            result.success(KeystoneCryptoHelper.decrypt(env, pass))
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("CRYPTO_ERROR", e.message, null)
                }
            }

        // Local device IANA timezone lookup for accurate local notification schedules.
        MethodChannel(messenger, "keystone/timezone")
            .setMethodCallHandler { call, result ->
                if (call.method == "getLocalTimezone") {
                    result.success(java.util.TimeZone.getDefault().id)
                } else {
                    result.notImplemented()
                }
            }

        // Home-screen widget updates & safe route handoff.
        widgetChannel = MethodChannel(
            messenger,
            KeystoneWidgetProvider.CHANNEL_NAME
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateWidget" -> {
                        val databaseName = call.argument<String>("databaseName")
                        val widgetTheme = call.argument<String>("widgetTheme")
                        val accentUnlocked = call.argument<Boolean>("widgetAccentUnlocked")
                        KeystoneWidgetUpdater.saveActiveDatabase(this, databaseName)
                        if (databaseName.isNullOrEmpty()) {
                            KeystoneWidgetThemeResolver.clearAccent(this)
                        } else if (widgetTheme != null || accentUnlocked != null) {
                            KeystoneWidgetThemeResolver.savePreferences(
                                this,
                                widgetTheme,
                                accentUnlocked
                            )
                        }
                        KeystoneWidgetUpdater.updateAllWidgets(this)
                        result.success(null)
                    }
                    "getInitialWidgetRoute" -> {
                        val route = pendingWidgetRoute
                        if (route != null) {
                            result.success(widgetPayload(route, pendingWidgetFocusMinutes))
                        } else {
                            result.success(null)
                        }
                        pendingWidgetRoute = null
                        pendingWidgetFocusMinutes = null
                    }
                    else -> result.notImplemented()
                }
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
