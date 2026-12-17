import 'dart:async';
import 'dart:io';

import 'package:aura/features/video/local_video.dart';
import 'package:aura/features/video/local_video_repository.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'video_player_screen.dart';

String _formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
}

class VideosScreen extends StatefulWidget {
  const VideosScreen({super.key});

  @override
  State<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends State<VideosScreen>
    with WidgetsBindingObserver {
  final _repository = LocalVideoRepository();
  final _search = TextEditingController();

  bool _checked = false;
  bool _granted = false;
  bool _loading = true;
  String? _error;
  List<LocalVideo> _videos = const [];
  String _query = '';
  String? _folder;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  // Au retour des réglages Android, on revérifie la permission.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _checked && !_granted) {
      unawaited(_check());
    }
  }

  Future<void> _check() async {
    try {
      final granted = await _repository.hasPermission();
      if (!mounted) return;
      setState(() {
        _checked = true;
        _granted = granted;
        _loading = granted;
        _error = null;
      });
      if (granted) await _scan();
    } catch (e, s) {
      debugPrint('Videos permission check failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _checked = true;
        _loading = false;
        _error = 'Impossible de vérifier l’accès aux vidéos.\n$e';
      });
    }
  }

  Future<void> _request() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final granted = await _repository.requestPermission();
      if (!mounted) return;
      setState(() {
        _granted = granted;
        _loading = granted;
      });
      if (granted) {
        await _scan();
      } else if (await _repository.isPermanentlyDenied()) {
        await openAppSettings();
      }
    } catch (e, s) {
      debugPrint('Videos permission request failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de demander l’accès aux vidéos.\n$e';
      });
    }
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final videos = await _repository.scan();
      if (!mounted) return;
      setState(() {
        _videos = videos;
        _loading = false;
      });
    } catch (e, s) {
      debugPrint('Videos scan failed: $e\n$s');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de lire les vidéos.\n$e';
      });
    }
  }

  List<LocalVideo> get _filtered {
    final q = _query.trim().toLowerCase();
    return _videos.where((v) {
      if (_folder != null && v.folder != _folder) return false;
      if (q.isEmpty) return true;
      return v.title.toLowerCase().contains(q) ||
          (v.folder ?? '').toLowerCase().contains(q);
    }).toList(growable: false);
  }

  void _open(List<LocalVideo> list, int index) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => VideoPlayerScreen(videos: list, index: index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vidéos'),
        actions: [
          if (_granted)
            IconButton(
              tooltip: 'Actualiser',
              onPressed: _loading ? null : _scan,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (!_checked || _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _Message(
        icon: Icons.videocam_off_rounded,
        title: 'Vidéos indisponibles',
        detail: _error!,
        action: 'Réessayer',
        onAction: _granted ? _scan : _check,
      );
    }
    if (!_granted) {
      return _Message(
        icon: Icons.video_library_rounded,
        title: 'Tes vidéos sont ici',
        detail: 'Autorise l’accès aux vidéos de cet appareil. Elles restent sur ton téléphone.',
        action: 'Autoriser l’accès',
        onAction: _request,
      );
    }
    if (_videos.isEmpty) {
      return _Message(
        icon: Icons.movie_outlined,
        title: 'Aucune vidéo trouvée',
        detail: 'Aucune vidéo n’a été trouvée sur cet appareil.',
        action: 'Analyser à nouveau',
        onAction: _scan,
      );
    }

    final list = _filtered;
    final folders = ({for (final v in _videos) if (v.folder != null) v.folder!}.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Rechercher une vidéo ou un dossier',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        if (folders.length > 1)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('Tous'),
                    selected: _folder == null,
                    onSelected: (_) => setState(() => _folder = null),
                  ),
                ),
                for (final folder in folders)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(folder),
                      selected: _folder == folder,
                      onSelected: (_) => setState(
                        () => _folder = _folder == folder ? null : folder,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${list.length} vidéo${list.length > 1 ? 's' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('Aucune vidéo ne correspond.'))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final tileWidth = (constraints.maxWidth - 32 - 12) / 2;
                    return GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 14,
                        mainAxisExtent: tileWidth * 9 / 16 + 66,
                      ),
                      itemCount: list.length,
                      itemBuilder: (context, index) => _VideoCard(
                        video: list[index],
                        repository: _repository,
                        onTap: () => _open(list, index),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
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
    final theme = Theme.of(context);
    final fallback = ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: const Center(child: Icon(Icons.movie_outlined, size: 32)),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FutureBuilder<String?>(
                    future: repository.thumbnail(video.id),
                    builder: (context, snapshot) {
                      final path = snapshot.data;
                      if (path == null) return fallback;
                      return Image.file(
                        File(path),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => fallback,
                      );
                    },
                  ),
                  Center(
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .45),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .65),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _formatDuration(video.duration),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            video.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            [
              if (video.folder != null) video.folder!,
              video.sizeLabel,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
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
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 52),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(detail, textAlign: TextAlign.center),
          const SizedBox(height: 18),
          FilledButton(onPressed: onAction, child: Text(action)),
        ],
      ),
    ),
  );
}