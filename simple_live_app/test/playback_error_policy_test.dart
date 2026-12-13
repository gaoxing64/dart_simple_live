import 'package:flutter_test/flutter_test.dart';
import 'package:simple_live_app/modules/live_room/player/playback_error_policy.dart';

void main() {
  test('mpv 坏分片产生的解码噪音被识别', () {
    expect(isDecodeNoisePlaybackError('Error decoding audio.'), isTrue);
    expect(isDecodeNoisePlaybackError('Error decoding video.'), isTrue);
    expect(isDecodeNoisePlaybackError('  Error decoding audio.  '), isTrue);
  });

  test('会话级/编码类错误不算解码噪音，仍须触发恢复', () {
    expect(
      isDecodeNoisePlaybackError('Failed to initialize a decoder'),
      isFalse,
    );
    expect(
      isDecodeNoisePlaybackError(
        'https: Stream ends prematurely at 58124, should be 107075',
      ),
      isFalse,
    );
    expect(isDecodeNoisePlaybackError('tcp: Connection reset by peer'), isFalse);
    expect(isDecodeNoisePlaybackError('Could not open/initialize audio device'), isFalse);
  });

  test('近似文本不误伤', () {
    expect(isDecodeNoisePlaybackError('error decoding audio.'), isFalse);
    expect(isDecodeNoisePlaybackError('Error decoding audio'), isFalse);
    expect(isDecodeNoisePlaybackError(''), isFalse);
  });
}
