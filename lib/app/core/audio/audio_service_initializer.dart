import 'package:audio_service/audio_service.dart';

import 'audio_handler.dart';


/// AudioService 初始化入口。
///
/// 必须在 main() 中、任何 AudioPlayerService 创建之前调用，
/// 保证系统播放栏和业务层共用同一个 AudioPlayer。
class AudioServiceInitializer {
  AudioServiceInitializer._();

  /// 全局唯一的系统播放栏 Handler。
  static late final KohaneAudioHandler handler;

  static Future<void> init() async {
    handler = await AudioService.init(
      builder: () => KohaneAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.kohane.music.channel.audio',
        androidNotificationChannelName: '音乐播放',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
  }
}
