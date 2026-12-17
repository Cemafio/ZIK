import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/aura_preferences_controller.dart';
import '../../app/theme/aura_accent.dart';
import '../../app/theme/aura_theme.dart';
import '../library/data/local_music_repository.dart';
import '../player/audio_playback_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _playback = AudioPlaybackController.instance;
  String _storageText = 'Checking your local library…';
  int _sleepMinutes = 0;
  bool _choosingBackground = false;
  double? _backgroundOpacityPreview;

  @override
  void initState() {
    super.initState();
    _loadStorageUsage();
  }

  Future<void> _loadStorageUsage() async {
    try {
      final repository = LocalMusicRepository();
      if (!await repository.hasLibraryPermission()) {
        if (mounted) {
          setState(() => _storageText = 'Music access is not enabled');
        }
        return;
      }
      final tracks = await repository.scan();
      var bytes = 0;
      for (final track in tracks) {
        try {
          bytes += await File(track.path).length();
        } on FileSystemException {
          // The file may have been removed since the media library was scanned.
        }
      }
      if (!mounted) return;
      setState(
        () => _storageText = '${tracks.length} tracks · ${_formatBytes(bytes)}',
      );
    } catch (_) {
      if (mounted) {
        setState(() => _storageText = 'Storage information unavailable');
      }
    }
  }

  Future<void> _chooseBackground() async {
    if (_choosingBackground) return;
    setState(() => _choosingBackground = true);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
        maxWidth: 2400,
      );
      if (image == null || !mounted) return;
      final support = await getApplicationSupportDirectory();
      final directory = Directory('${support.path}/aura_backgrounds');
      await directory.create(recursive: true);
      final extension = image.name.contains('.')
          ? image.name.split('.').last.toLowerCase()
          : 'jpg';
      final safeExtension =
          const {'jpg', 'jpeg', 'png', 'webp', 'heic'}.contains(extension)
          ? extension
          : 'jpg';
      final destination = File(
        '${directory.path}/background_${DateTime.now().millisecondsSinceEpoch}.$safeExtension',
      );
      await File(image.path).copy(destination.path);
      if (!mounted) {
        await destination.delete();
        return;
      }
      final preferences = AuraPreferencesController.instance;
      final previousPath = preferences.backgroundImagePath;
      await preferences.setBackgroundImage(destination.path);
      await _deleteOwnedBackground(previousPath);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not set this image as background.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _choosingBackground = false);
    }
  }

  Future<void> _removeBackground() async {
    final preferences = AuraPreferencesController.instance;
    final previousPath = preferences.backgroundImagePath;
    await preferences.setBackgroundImage(null);
    await _deleteOwnedBackground(previousPath);
  }

  Future<void> _deleteOwnedBackground(String? path) async {
    if (path == null) return;
    try {
      final directory = await getApplicationSupportDirectory();
      final ownedDirectory = Directory('${directory.path}/aura_backgrounds');
      final file = File(path);
      if (file.path.startsWith('${ownedDirectory.path}/') &&
          await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      // The image may already have been removed by the operating system.
    }
  }

  @override
  Widget build(BuildContext context) {
    final preferences = AuraPreferencesController.instance;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 34, 24, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // const _SettingsHeader(),
                    const SizedBox(height: 30),
                    const _SectionTitle('Appearance'),
                    const SizedBox(height: 10),
                    _SettingsPanel(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Theme'),
                            const SizedBox(height: 12),
                            AnimatedBuilder(
                              animation: preferences,
                              builder: (context, _) => SizedBox(
                                width: double.infinity,
                                child: SegmentedButton<ThemeMode>(
                                  showSelectedIcon: false,
                                  segments: const [
                                    ButtonSegment(
                                      value: ThemeMode.dark,
                                      label: Text('Dark'),
                                      icon: Icon(Icons.dark_mode_outlined),
                                    ),
                                    ButtonSegment(
                                      value: ThemeMode.light,
                                      label: Text('Light'),
                                      icon: Icon(Icons.light_mode_outlined),
                                    ),
                                    ButtonSegment(
                                      value: ThemeMode.system,
                                      label: Text('System'),
                                      icon: Icon(
                                        Icons.settings_brightness_outlined,
                                      ),
                                    ),
                                  ],
                                  selected: {preferences.themeMode},
                                  onSelectionChanged: (value) =>
                                      preferences.setThemeMode(value.first),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Text('Accent color'),
                            const SizedBox(height: 10),
                            AnimatedBuilder(
                              animation: preferences,
                              builder: (context, _) => Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  for (final accent in AuraAccents.all)
                                    Tooltip(
                                      message: accent.name,
                                      child: Semantics(
                                        button: true,
                                        selected:
                                            preferences.accent.id == accent.id,
                                        label: '${accent.name} accent color',
                                        child: InkWell(
                                          onTap: () =>
                                              preferences.setAccent(accent.id),
                                          customBorder: const CircleBorder(),
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 180,
                                            ),
                                            width: 42,
                                            height: 42,
                                            padding: const EdgeInsets.all(4),
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color:
                                                    preferences.accent.id ==
                                                        accent.id
                                                    ? accent.highlight
                                                    : Colors.transparent,
                                                width: 2,
                                              ),
                                            ),
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: accent.accent,
                                              ),
                                              child:
                                                  preferences.accent.id ==
                                                      accent.id
                                                  ? const Icon(
                                                      Icons.check_rounded,
                                                      size: 18,
                                                      color: Colors.white,
                                                    )
                                                  : null,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Text('App background'),
                            const SizedBox(height: 10),
                            AnimatedBuilder(
                              animation: preferences,
                              builder: (context, _) {
                                final imagePath =
                                    preferences.backgroundImagePath;
                                final imageOpacity =
                                    _backgroundOpacityPreview ??
                                    preferences.backgroundOpacity;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(16),
                                      child: SizedBox(
                                        height: 128,
                                        width: double.infinity,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    AuraColors.accent
                                                        .withValues(
                                                          alpha: 0.55,
                                                        ),
                                                    AuraColors.blue.withValues(
                                                      alpha: 0.5,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (imagePath != null)
                                              Opacity(
                                                opacity: imageOpacity,
                                                child: Image.file(
                                                  File(imagePath),
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, _, _) =>
                                                      const SizedBox.shrink(),
                                                ),
                                              ),
                                            DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: LinearGradient(
                                                  begin: Alignment.topCenter,
                                                  end: Alignment.bottomCenter,
                                                  colors: [
                                                    Colors.black.withValues(
                                                      alpha: 0.05,
                                                    ),
                                                    Colors.black.withValues(
                                                      alpha: 0.55,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            Align(
                                              alignment: Alignment.bottomLeft,
                                              child: Padding(
                                                padding: const EdgeInsets.all(
                                                  14,
                                                ),
                                                child: Text(
                                                  imagePath == null
                                                      ? 'AURA gradient'
                                                      : 'Your photo',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (imagePath != null) ...[
                                      const SizedBox(height: 12),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.brightness_6_outlined,
                                            size: 18,
                                          ),
                                          Expanded(
                                            child: Slider(
                                              value: imageOpacity,
                                              min: 0.08,
                                              max: 0.7,
                                              onChanged: (value) => setState(
                                                () =>
                                                    _backgroundOpacityPreview =
                                                        value,
                                              ),
                                              onChangeEnd: (value) async {
                                                await preferences
                                                    .setBackgroundOpacity(
                                                      value,
                                                    );
                                                if (mounted) {
                                                  setState(
                                                    () =>
                                                        _backgroundOpacityPreview =
                                                            null,
                                                  );
                                                }
                                              },
                                            ),
                                          ),
                                          Text(
                                            '${(imageOpacity * 100).round()}%',
                                          ),
                                        ],
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 10,
                                      runSpacing: 8,
                                      children: [
                                        FilledButton.tonalIcon(
                                          onPressed: _choosingBackground
                                              ? null
                                              : _chooseBackground,
                                          icon: _choosingBackground
                                              ? const SizedBox.square(
                                                  dimension: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                )
                                              : const Icon(
                                                  Icons.wallpaper_rounded,
                                                ),
                                          label: Text(
                                            imagePath == null
                                                ? 'Choose a photo'
                                                : 'Change photo',
                                          ),
                                        ),
                                        if (imagePath != null)
                                          TextButton.icon(
                                            onPressed: _removeBackground,
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                            ),
                                            label: const Text('Remove'),
                                          ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    const _SectionTitle('Playback'),
                    const SizedBox(height: 10),
                    _SettingsPanel(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.speed_rounded),
                            title: const Text('Playback speed'),
                            subtitle: const Text(
                              'Applies to the current track',
                            ),
                            trailing: DropdownButton<double>(
                              value: _supportedSpeed(_playback.player.speed),
                              underline: const SizedBox.shrink(),
                              items: const [0.75, 1, 1.25, 1.5, 2]
                                  .map(
                                    (speed) => DropdownMenuItem(
                                      value: speed.toDouble(),
                                      child: Text('$speed×'),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (speed) {
                                if (speed != null) {
                                  _playback.setPlaybackSpeed(speed);
                                }
                                setState(() {});
                              },
                            ),
                          ),
                          const Divider(height: 1, indent: 56),
                          ListTile(
                            leading: const Icon(Icons.timer_outlined),
                            title: const Text('Sleep timer'),
                            subtitle: Text(
                              _sleepMinutes == 0
                                  ? 'Off'
                                  : 'Pause after $_sleepMinutes minutes',
                            ),
                            trailing: DropdownButton<int>(
                              value: _sleepMinutes,
                              underline: const SizedBox.shrink(),
                              items: const [0, 15, 30, 45, 60]
                                  .map(
                                    (minutes) => DropdownMenuItem(
                                      value: minutes,
                                      child: Text(
                                        minutes == 0 ? 'Off' : '${minutes}m',
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (minutes) {
                                if (minutes == null) return;
                                setState(() => _sleepMinutes = minutes);
                                _playback.setSleepTimer(
                                  minutes == 0
                                      ? null
                                      : Duration(minutes: minutes),
                                );
                              },
                            ),
                          ),
                          const Divider(height: 1, indent: 56),
                          const ListTile(
                            leading: Icon(Icons.swap_horiz_rounded),
                            title: Text('Gapless playback'),
                            subtitle: Text(
                              'Enabled for consecutive tracks in the local queue',
                            ),
                            trailing: Icon(Icons.check_circle_outline_rounded),
                          ),
                          const Divider(height: 1, indent: 56),
                          const ListTile(
                            leading: Icon(Icons.speaker_rounded),
                            title: Text('Audio output'),
                            subtitle: Text(
                              'Choose speakers or Bluetooth from your device controls',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    const _SectionTitle('Audio effects'),
                    const SizedBox(height: 10),
                    const _SettingsPanel(
                      child: ListTile(
                        leading: Icon(Icons.equalizer_rounded),
                        title: Text('Equalizer'),
                        subtitle: Text(
                          'Not available on this device audio backend. AURA does not simulate audio effects.',
                        ),
                        trailing: Icon(Icons.info_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: 26),
                    const _SectionTitle('Your library'),
                    const SizedBox(height: 10),
                    _SettingsPanel(
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.folder_open_rounded),
                            title: const Text('Local music storage'),
                            subtitle: Text(_storageText),
                            trailing: IconButton(
                              tooltip: 'Refresh storage information',
                              onPressed: _loadStorageUsage,
                              icon: const Icon(Icons.refresh_rounded),
                            ),
                          ),
                          const Divider(height: 1, indent: 56),
                          ListTile(
                            leading: const Icon(Icons.library_music_outlined),
                            title: const Text('Scan music library'),
                            subtitle: const Text(
                              'Refresh tracks from this device',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => context.go('/library'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    _SettingsPanel(
                      child: ListTile(
                        leading: const Icon(Icons.info_outline_rounded),
                        title: const Text('About AURA'),
                        subtitle: const Text(
                          'Version 0.1.0 · Local music player',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => showAboutDialog(
                          context: context,
                          applicationName: 'AURA',
                          applicationVersion: '0.1.0',
                          applicationLegalese:
                              'A private music player for audio stored on your device.',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

double _supportedSpeed(double speed) {
  const values = [0.75, 1.0, 1.25, 1.5, 2.0];
  return values.reduce((a, b) => (a - speed).abs() < (b - speed).abs() ? a : b);
}

String _formatBytes(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2),
    child: Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: AuraColors.highlight,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AuraColors.accent.withValues(alpha: 0.38),
                blurRadius: 8,
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: AuraColors.highlight,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.25,
          ),
        ),
      ],
    ),
  );
}

// class _SettingsHeader extends StatelessWidget {
//   const _SettingsHeader();

//   @override
//   Widget build(BuildContext context) {
//     final palette = AuraPalette.of(context);
//     final dark = Theme.of(context).brightness == Brightness.dark;
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(22),
//       decoration: BoxDecoration(
//         borderRadius: BorderRadius.circular(26),
//         border: Border.all(color: palette.border),
//         gradient: LinearGradient(
//           begin: Alignment.topLeft,
//           end: Alignment.bottomRight,
//           colors: dark
//               ? [const Color(0xFF252039), const Color(0xFF151722)]
//               : [const Color(0xFFECE5FA), const Color(0xFFF8F6FC)],
//         ),
//       ),
//       child: Row(
//         children: [
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   'YOUR SPACE',
//                   style: Theme.of(context).textTheme.labelSmall?.copyWith(
//                     color: AuraColors.highlight,
//                     letterSpacing: 1.8,
//                     fontWeight: FontWeight.w800,
//                   ),
//                 ),
//                 const SizedBox(height: 9),
//                 Text(
//                   'You',
//                   style: Theme.of(context).textTheme.headlineLarge?.copyWith(
//                     fontSize: 38,
//                   ),
//                 ),
//                 const SizedBox(height: 5),
//                 Text(
//                   'Make AURA feel like yours.',
//                   style: Theme.of(
//                     context,
//                   ).textTheme.bodyMedium?.copyWith(color: palette.muted),
//                 ),
//               ],
//             ),
//           ),
//           const SizedBox(width: 12),
//           Container(
//             width: 58,
//             height: 58,
//             decoration: BoxDecoration(
//               shape: BoxShape.circle,
//               gradient: LinearGradient(
//                 colors: [
//                   AuraColors.highlight,
//                   AuraColors.accent,
//                   AuraColors.blue,
//                 ],
//               ),
//               boxShadow: [
//                 BoxShadow(
//                   color: AuraColors.accent.withValues(alpha: 0.3),
//                   blurRadius: 20,
//                 ),
//               ],
//             ),
//             child: const Icon(
//               Icons.person_rounded,
//               color: Colors.white,
//               size: 28,
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AuraPalette.of(context).raisedSurface.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AuraPalette.of(context).border),
    ),
    child: child,
  );
}
