import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:aura/data/app_provider.dart';
import 'package:aura/features/video/local_video.dart';
import 'package:aura/features/video/local_video_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/theme/aura_theme.dart';
import 'video_player_screen.dart';

String _formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
}

class VideosScreen extends ConsumerStatefulWidget {
  const VideosScreen({super.key});

  @override
  ConsumerState<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends ConsumerState<VideosScreen>
    with WidgetsBindingObserver {
  final _repository = LocalVideoRepository();
  final _search = TextEditingController();

  bool _checked = false;
  bool _granted = false;
  String? _permissionError; // seulement pour les erreurs de permission
  String _query = '';
  String? _folder;
  bool isLoading = false; // ← pour le provider, pas de _loading interne

  // ← plus de _loading ni de _videos ici
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_checkPermissionOnly()); // ← ne scanne plus
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  // Back from Android settings: check the permission again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _checked && !_granted) {
      unawaited(_checkPermissionOnly());
    }
  }


  /// Seulement la permission, PAS le scan
  Future<void> _checkPermissionOnly() async {
    try {
      final granted = await _repository.hasPermission();
      if (!mounted) return;
      setState(() {
        _checked = true;
        _granted = granted;
        _permissionError = null;
      });
      // ← NE PAS appeler le scan ici
    } catch (e, s) {
      debugPrint('Videos permission check failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _checked = true;
        _permissionError = 'Could not check access to your videos.\n$e';
      });
    }
  }

  Future<void> _request() async {
    setState(() => _permissionError = null);
    try {
      final granted = await _repository.requestPermission();
      if (!mounted) return;
      setState(() => _granted = granted);

      if (granted) {
        // Première fois qu'on a la permission → on force le chargement
        ref.invalidate(videoListProvider);
      } else if (await _repository.isPermanentlyDenied()) {
        await openAppSettings();
      }
    } catch (e, s) {
      debugPrint('Videos permission request failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _permissionError = 'Could not request access to your videos.\n$e';
      });
    }
  }

  void _rescan() {
    ref.invalidate(videoListProvider);
  }


  List<LocalVideo> get _filtered  {
    final videosAsync = ref.watch(videoListProvider);
    final videos = videosAsync.value ?? const <LocalVideo>[];
    final q = _query.trim().toLowerCase();
    return videos
        .where((v) {
          if (_folder != null && v.folder != _folder) return false;
          if (q.isEmpty) return true;
          return v.title.toLowerCase().contains(q) ||
              (v.folder ?? '').toLowerCase().contains(q);
        })
        .toList(growable: false);
  }

  void _open(List<LocalVideo> list, int index) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => VideoPlayerScreen(videos: list, index: index),
      ),
    );
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 760;
    // === ICI on utilise le provider ===
    final videosAsync = ref.watch(videoListProvider);

    final videos = videosAsync.value ?? const <LocalVideo>[];
    final isLoading = videosAsync.isLoading;
    final error = videosAsync.error?.toString() ?? _permissionError;

    final ready =
        _checked &&
        !isLoading &&
        error == null &&
        _granted &&
        videos.isNotEmpty;

    final list = ready
        ? _filtered
        : const <LocalVideo>[]; // adapte _filtered

    final folders = ready
        ? ({
              for (final v in videos)
                if (v.folder != null) v.folder!,
            }.toList()
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())))
        : const <String>[];

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  wide ? 40 : 24,
                  20,
                  wide ? 40 : 24,
                  18,
                ),
                child: _header(
                  context,
                  palette: palette,
                  wide: wide,
                  showTools: ready,
                  folders: folders,
                  count: list.length,
                ),
              ),
            ),
          ),
        ),
        ..._content(context, palette, width, wide, list),
      ],
    );
  }

  Widget _header(
    BuildContext context, {
    required AuraPalette palette,
    required bool wide,
    required bool showTools,
    required List<String> folders,
    required int count,
  }) {
    final tonal = IconButton.styleFrom(
      backgroundColor: palette.overlay.withValues(alpha: 0.06),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (Navigator.of(context).canPop()) ...[
              IconButton.filledTonal(
                tooltip: 'Back',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded),
                style: tonal,
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'YOUR VIDEOS',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AuraColors.highlight,
                      letterSpacing: 2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Videos',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontSize: wide ? 46 : 40,
                    ),
                  ),
                ],
              ),
            ),
            if (_granted)
              IconButton.filledTonal(
                tooltip: 'Rescan videos',
                onPressed: isLoading ? null : _rescan,
                icon: const Icon(Icons.refresh_rounded),
                style: tonal,
              ),
          ],
        ),
        if (showTools) ...[
          const SizedBox(height: 23),
          TextField(
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search videos or folders',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: _clearSearch,
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          if (folders.length > 1) ...[
            const SizedBox(height: 19),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _folder == null,
                    onSelected: (_) => setState(() => _folder = null),
                  ),
                  for (final folder in folders) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(folder),
                      selected: _folder == folder,
                      onSelected: (_) => setState(
                        () => _folder = _folder == folder ? null : folder,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            '$count video${count == 1 ? '' : 's'}',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: palette.muted),
          ),
        ],
      ],
    );
  }

  List<Widget> _content(
    BuildContext context,
    AuraPalette palette,
    double width,
    bool wide,
    List<LocalVideo> list,
  ) {
    if (!_checked || isLoading) {
      return const [
        SliverFillRemaining(hasScrollBody: false, child: _LoadingVideos()),
      ];
    }
    if (_permissionError != null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _VideoMessage(
            icon: Icons.videocam_off_rounded,
            title: 'Videos could not load',
            detail: _permissionError!,
            action: 'Try again',
            onAction: _granted ? _rescan : _checkPermissionOnly,
          ),
        ),
      ];
    }
    if (!_granted) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _VideoMessage(
            icon: Icons.video_library_rounded,
            title: 'Your videos belong here',
            detail:
                'Allow access to videos on this device. They stay on your device.',
            action: 'Allow video access',
            onAction: _request,
          ),
        ),
      ];
    }
    if (list.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _VideoMessage(
            icon: Icons.movie_outlined,
            title: 'No videos found yet',
            detail: 'No video files were found on this device.',
            action: 'Scan again',
            onAction: _rescan,
          ),
        ),
      ];
    }
    if (list.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _VideoMessage(
            icon: Icons.search_off_rounded,
            title: 'No matching videos',
            detail: 'Try another title or folder name.',
            action: 'Clear filters',
            onAction: () {
              _search.clear();
              setState(() {
                _query = '';
                _folder = null;
              });
            },
          ),
        ),
      ];
    }

    // Same centred 1040 px column as the other pages.
    final contentWidth = math.min(width, 1040.0);
    final side = (width - contentWidth) / 2 + (wide ? 40.0 : 24.0);
    final columns = wide ? 3 : 2;
    const gap = 14.0;
    final tileWidth = (width - side * 2 - gap * (columns - 1)) / columns;

    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(side, 4, side, 32),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: gap,
            mainAxisSpacing: gap,
            mainAxisExtent: tileWidth * 9 / 16 + 86,
          ),
          itemCount: list.length,
          itemBuilder: (context, index) => _VideoCard(
            video: list[index],
            repository: _repository,
            onTap: () => _open(list, index),
          ),
        ),
      ),
    ];
  }
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({
    required this.video,
    required this.repository,
    required this.onTap,
  });
  final LocalVideo video;
  final LocalVideoRepository repository;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AuraPalette.of(context);
    final theme = Theme.of(context);
    return Material(
      color: palette.raisedSurface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FutureBuilder<String?>(
                    future: repository.thumbnail(video.id),
                    builder: (context, snapshot) {
                      final path = snapshot.data;
                      if (path == null) return const _ThumbFallback();
                      return Image.file(
                        File(path),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const _ThumbFallback(),
                      );
                    },
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.5),
                        ],
                        stops: const [0.55, 1],
                      ),
                    ),
                  ),
                  Center(
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AuraColors.accent.withValues(alpha: 0.9),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _formatDuration(video.duration),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (video.folder != null) video.folder!,
                      video.sizeLabel,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThumbFallback extends StatelessWidget {
  const _ThumbFallback();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AuraColors.accent.withValues(alpha: 0.62),
          const Color(0xFF20232D),
          const Color(0xFF11131B),
        ],
      ),
    ),
    child: Center(
      child: Icon(
        Icons.movie_outlined,
        size: 36,
        color: Colors.white.withValues(alpha: 0.45),
      ),
    ),
  );
}

class _LoadingVideos extends StatelessWidget {
  const _LoadingVideos();

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        const SizedBox(height: 16),
        Text(
          'Looking for your videos…',
          style: TextStyle(color: AuraPalette.of(context).muted),
        ),
      ],
    ),
  );
}

class _VideoMessage extends StatelessWidget {
  const _VideoMessage({
    required this.icon,
    required this.title,
    required this.detail,
    required this.action,
    required this.onAction,
  });
  final IconData icon;
  final String title;
  final String detail;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 28, 28, 56),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 116,
              height: 116,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AuraColors.accent.withValues(alpha: 0.23),
                    AuraColors.accent.withValues(alpha: 0.025),
                  ],
                ),
                border: Border.all(
                  color: AuraColors.highlight.withValues(alpha: 0.1),
                ),
              ),
              child: Icon(icon, size: 40, color: AuraColors.highlight),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 10),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AuraPalette.of(context).muted,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(action),
            ),
          ],
        ),
      ),
    ),
  );
}
