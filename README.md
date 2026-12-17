# AURA

AURA is a local-first music player with a cinematic, restrained visual identity.

## Current status

Phases 1 and 2 establish the Flutter package, Riverpod root scope, GoRouter shell, AURA design tokens, responsive navigation, Home, Discover, and Library. The Library now requests music access and reads the device audio catalogue, including track metadata and available artwork. Discover search and mood/genre selection work locally; library search and Songs/Albums/Artists browsing use the local catalogue. Playback, playlists, favorites persistence, and the active mini-player are still future work.

The workspace includes native `android/` and `ios/` runners. To resolve dependencies and inspect the project, run:

```sh
flutter pub get
flutter analyze
```

The package targets Dart 3.10 or newer. `media_browser` is constrained to 1.2.x so it remains compatible with the Flutter 3.41 / Dart 3.11 SDK currently configured for this workspace. Android and iOS audio library permissions are configured in their native runners.

The audio catalogue plugin is [media_browser](https://pub.dev/packages/media_browser), which queries local audio metadata and artwork on Android and iOS. The permission prompt is initiated from the Library screen. Background playback and audio controls remain for the audio-engine phase.

# Icons:
HugeIcons.strokeRoundedHome/05
HugeIcons.strokeRoundedListMusic
HugeIcons.strokeRoundedShuffle
next: HugeIcons.strokeRoundedForward02
HugeIcons.strokeRoundedNext
HugeIcons.strokeRoundedPrevious
HugeIcons.strokeRoundedArrowReloadHorizontal
HugeIcons.strokeRoundedPlaylist01
HugeIcons.strokeRoundedPlaySquare
HugeIcons.strokeRoundedPause

# Pour les video locals:
flutter pub add video_player chewie