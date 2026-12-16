package com.golive.app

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
    }
}
