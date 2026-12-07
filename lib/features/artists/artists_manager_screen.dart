import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'data/artist_repository.dart';
import 'domain/artist.dart';

class ArtistsManagerScreen extends StatefulWidget {
  const ArtistsManagerScreen({
    required this.repository,
    this.detectedNames = const [],
    super.key,
  });

  final ArtistRepository repository;

  /// Noms d'artistes trouvés dans les tags des morceaux locaux.
  final List<String> detectedNames;

  @override
  State<ArtistsManagerScreen> createState() => _ArtistsManagerScreenState();
}

class _ArtistsManagerScreenState extends State<ArtistsManagerScreen> {
  ArtistDirectory _directory = ArtistDirectory.empty;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final directory = await widget.repository.directory();
      if (!mounted) return;
      setState(() {
        _directory = directory;
        _loading = false;
      });
    } catch (e, s) {
      debugPrint('Load artist profiles failed: $e\n$s');
      if (!mounted) return;
      setState(() => _loading = false);
      _toast('Erreur : $e');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit({Artist? existing, String? prefillName}) async {
    final result = await showDialog<_EditorResult>(
      context: context,
      builder: (_) => _ArtistDialog(existing: existing, prefillName: prefillName),
    );
    if (result == null) return;
    try {
      await widget.repository.save(
        existing: existing,
        name: result.name,
        aliases: result.aliases,
        pickedPhotoPath: result.photoPath,
        removePhoto: result.removePhoto,
      );
      await _reload();
    } catch (e, s) {
      debugPrint('Save artist failed: $e\n$s');
      _toast('Impossible d\'enregistrer (ce nom existe peut-être déjà).');
    }
  }

  Future<void> _delete(Artist artist) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer ${artist.name} ?'),
        content: const Text(
          'Seul le profil est supprimé. Tes musiques ne sont pas touchées.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repository.delete(artist);
      await _reload();
    } catch (e, s) {
      debugPrint('Delete artist failed: $e\n$s');
      _toast('Suppression impossible : $e');
    }
  }

  List<String> get _unmatched {
    final seen = <String>{};
    final result = <String>[];
    for (final name in widget.detectedNames) {
      final trimmed = name.trim();
      if (trimmed.isEmpty || trimmed == 'Unknown artist') continue;
      if (_directory.match(trimmed) != null) continue;
      if (seen.add(ArtistDirectory.normalize(trimmed))) result.add(trimmed);
    }
    result.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final unmatched = _unmatched;
    final artists = _directory.artists;
    return Scaffold(
      appBar: AppBar(title: const Text('Mes artistes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Nouvel artiste'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                if (unmatched.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                    child: Text(
                      'Détectés dans ta musique, sans profil',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final name in unmatched)
                        ActionChip(
                          avatar: const Icon(Icons.add_rounded, size: 18),
                          label: Text(name),
                          onPressed: () => _edit(prefillName: name),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
                if (artists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('Aucun profil pour le moment.')),
                  ),
                for (final artist in artists)
                  ListTile(
                    leading: _AvatarPhoto(path: artist.photoPath, radius: 26),
                    title: Text(artist.name),
                    subtitle: artist.aliases.isEmpty
                        ? null
                        : Text('Alias : ${artist.aliases.join(', ')}'),
                    onTap: () => _edit(existing: artist),
                    trailing: IconButton(
                      tooltip: 'Supprimer',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => _delete(artist),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _EditorResult {
  const _EditorResult({
    required this.name,
    required this.aliases,
    this.photoPath,
    this.removePhoto = false,
  });
  final String name;
  final String aliases;
  final String? photoPath;
  final bool removePhoto;
}

class _ArtistDialog extends StatefulWidget {
  const _ArtistDialog({this.existing, this.prefillName});
  final Artist? existing;
  final String? prefillName;

  @override
  State<_ArtistDialog> createState() => _ArtistDialogState();
}

class _ArtistDialogState extends State<_ArtistDialog> {
  late final TextEditingController _name;
  late final TextEditingController _aliases;
  String? _pickedPath;
  bool _removePhoto = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
      text: widget.existing?.name ?? widget.prefillName ?? '',
    );
    _aliases = TextEditingController(
      text: widget.existing?.aliases.join(', ') ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _aliases.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 900,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _pickedPath = picked.path;
        _removePhoto = false;
      });
    } catch (e, s) {
      debugPrint('Pick photo failed: $e\n$s');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Photo impossible : $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentPhoto =
        _removePhoto ? null : (_pickedPath ?? widget.existing?.photoPath);
    return AlertDialog(
      title: Text(widget.existing == null ? 'Nouvel artiste' : 'Modifier'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: _pickPhoto,
              child: _AvatarPhoto(path: currentPhoto, radius: 48),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: _pickPhoto,
                  icon: const Icon(Icons.photo_library_rounded),
                  label: const Text('Photo'),
                ),
                if (currentPhoto != null)
                  TextButton(
                    onPressed: () => setState(() {
                      _pickedPath = null;
                      _removePhoto = true;
                    }),
                    child: const Text('Retirer'),
                  ),
              ],
            ),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nom'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _aliases,
              decoration: const InputDecoration(
                labelText: 'Alias (séparés par des virgules)',
                helperText: 'Autres écritures du nom dans tes fichiers',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            if (name.isEmpty) return;
            Navigator.pop(
              context,
              _EditorResult(
                name: name,
                aliases: _aliases.text,
                photoPath: _pickedPath,
                removePhoto: _removePhoto,
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _AvatarPhoto extends StatelessWidget {
  const _AvatarPhoto({required this.path, required this.radius});
  final String? path;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final photo = path;
    return CircleAvatar(
      radius: radius,
      backgroundImage:
          photo == null || photo.isEmpty ? null : FileImage(File(photo)),
      child: photo == null || photo.isEmpty
          ? Icon(Icons.person_rounded, size: radius)
          : null,
    );
  }
}