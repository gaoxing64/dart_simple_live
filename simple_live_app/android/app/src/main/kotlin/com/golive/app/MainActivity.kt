package com.golive.app

import com.ryanheise.audioservice.AudioServiceActivity

// 父类使用 AudioServiceActivity，确保 audio_service 在进程重建后复用同一个 FlutterEngine。
class MainActivity : AudioServiceActivity()
