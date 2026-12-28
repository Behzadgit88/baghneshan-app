import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';

/// لرزش و صدای کوتاه تأیید رسیدن.
class ArrivalFeedback {
  final AudioPlayer _player = AudioPlayer();

  Future<void> arrived() async {
    try {
      final has = await Vibration.hasVibrator();
      if (has == true) {
        await Vibration.vibrate(pattern: [0, 300, 150, 300]);
      } else {
        await HapticFeedback.heavyImpact();
      }
    } catch (_) {
      try {
        await HapticFeedback.heavyImpact();
      } catch (_) {}
    }
    try {
      await _player.stop();
      await _player.play(AssetSource('beep.wav'));
    } catch (_) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }
  }

  Future<void> dispose() => _player.dispose();
}
