import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audio_service/audio_service.dart';

import 'app/aura_preferences_controller.dart';
import 'app/app.dart';
import 'features/player/audio_playback_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuraPreferencesController.instance.load();
  await AudioService.init<AudioPlaybackController>(
    builder: () => AudioPlaybackController.instance,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.aura.audio',
      androidNotificationChannelName: 'AURA playback',
      androidNotificationChannelDescription:
          'Controls for music playing in AURA',
      androidStopForegroundOnPause: true,
    ),
  );
  runApp(const ProviderScope(child: AuraApp()));
}
