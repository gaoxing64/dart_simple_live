package com.golive.app

import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.ConnectivityManager
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

// 父类使用 AudioServiceActivity，确保 audio_service 在进程重建后复用同一个 FlutterEngine。
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val app = applicationContext
        MethodChannel(
            messenger, "com.golive.app/player", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            if (call.method != "getCaFile") {
                result.notImplemented()
            } else {
                try {
                    result.success(PlayerTrustStore.caFile(app.noBackupFilesDir))
                } catch (e: Exception) {
                    result.error("CA_FILE", e.message, null)
                }
            }
        }
        MethodChannel(messenger, "com.golive.app/proxy", StandardMethodCodec.INSTANCE)
            .setMethodCallHandler { call, result ->
                if (call.method != "getSystemProxy") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(readSystemProxy(app))
            }
        MethodChannel(messenger, "com.golive.app/playback_ui", StandardMethodCodec.INSTANCE)
            .setMethodCallHandler { call, result ->
                if (call.method != "getPlaybackHost") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val uiModeType = resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK
                val automotive = packageManager.hasSystemFeature(PackageManager.FEATURE_AUTOMOTIVE)
                val carMode = uiModeType == Configuration.UI_MODE_TYPE_CAR
                val dockedMode = uiModeType == Configuration.UI_MODE_TYPE_DESK
                result.success(
                    mapOf(
                        "hostTransportHud" to (automotive || carMode || dockedMode),
                        "kind" to when {
                            automotive -> "automotive"
                            carMode -> "car"
                            dockedMode -> "desk"
                            else -> "none"
                        }
                    )
                )
            }
    }

    private fun readSystemProxy(context: Context): Map<String, Any?> {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        val proxyInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            cm?.defaultProxy
        } else {
            null
        }
        if (proxyInfo != null) {
            val pac = proxyInfo.pacFileUrl?.toString()?.takeIf { it.isNotBlank() }
            val host = proxyInfo.host?.takeIf { it.isNotBlank() }
            val port = proxyInfo.port.takeIf { it in 1..65535 }
            val excludes = proxyInfo.exclusionList?.filter { it.isNotBlank() }.orEmpty()
            return mapOf(
                "httpHost" to host,
                "httpPort" to port,
                "pacUrl" to pac,
                "bypass" to excludes
            )
        }
        val sysHost = System.getProperty("http.proxyHost")?.takeIf { it.isNotBlank() }
        val sysPort = System.getProperty("http.proxyPort")?.toIntOrNull()?.takeIf { it in 1..65535 }
        val sysBypass = System.getProperty("http.nonProxyHosts")?.takeIf { it.isNotBlank() }
        return mapOf(
            "httpHost" to sysHost,
            "httpPort" to sysPort,
            "bypass" to sysBypass
        )
    }
}
