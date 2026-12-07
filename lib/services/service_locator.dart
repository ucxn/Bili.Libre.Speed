import 'dart:io' show Platform;

import 'package:PiliBro/services/audio_handler.dart';
import 'package:PiliBro/services/audio_session.dart';
import 'package:PiliBro/services/playback_focus.dart';

VideoPlayerServiceHandler? videoPlayerServiceHandler;
AudioSessionHandler? audioSessionHandler;

Future<void> setupServiceLocator() async {
  final audio = await initAudioService();
  videoPlayerServiceHandler = audio;
  audioSessionHandler = AudioSessionHandler();
  PlaybackFocus.init();
}

Future<void> setupWindowsMediaSession() async {
  final m = RegExp(r'(\d+)\.\d+ \(Build ').firstMatch(
    Platform.operatingSystemVersion,
  );
  if (m == null || int.parse(m.group(1)!) < 10) return;
  try {
    videoPlayerServiceHandler = await initAudioService();
  } catch (_) {}
}
