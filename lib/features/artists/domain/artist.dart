class Artist {
  const Artist({
    required this.id,
    required this.name,
    this.aliases = const [],
    this.photoPath,
  });

  final int id;
  final String name;
  final List<String> aliases;
  final String? photoPath;

  factory Artist.fromMap(Map<String, Object?> m) => Artist(
        id: m['id'] as int,
        name: m['name'] as String,
        aliases: ((m['aliases'] as String?) ?? '')
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false),
        photoPath: m['photo_path'] as String?,
      );
}

/// Sert à retrouver le profil d'un artiste à partir du tag d'un morceau.
class ArtistDirectory {
    ArtistDirectory(this.artists, {Map<String, int> overrides = const {}}) {
    for (final artist in artists) {
      _index[normalize(artist.name)] = artist;
      for (final alias in artist.aliases) {
        _index.putIfAbsent(normalize(alias), () => artist);
      }
    }
    final byId = {for (final a in artists) a.id: a};
    for (final entry in overrides.entries) {
      final artist = byId[entry.value];
      if (artist != null) _byPath[entry.key] = artist;
    }
  }

  static final empty = ArtistDirectory(const []);

  final List<Artist> artists;
  final Map<String, Artist> _index = {};
  final Map<String, Artist> _byPath = {};

  /// Profil affecté manuellement à ce fichier (ou null).
  Artist? forPath(String path) => _byPath[path];

  /// Cherche un nom ou alias de profil dans un texte libre
  /// (nom de fichier, dossier). Le nom le plus long gagne.
  Artist? matchInText(String text) {
    final haystack =
        ' ${normalize(text.replaceAll(RegExp(r'[_\-\.\(\)\[\]]'), ' '))} ';
    Artist? best;
    var bestLength = 0;
    for (final entry in _index.entries) {
      if (entry.key.length < 3) continue;
      if (haystack.contains(' ${entry.key} ') && entry.key.length > bestLength) {
        best = entry.value;
        bestLength = entry.key.length;
      }
    }
    return best;
  }

  static const _accents = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u',
    'ç': 'c', 'ñ': 'n',
  };

  static String normalize(String value) {
    final buffer = StringBuffer();
    for (final char in value.toLowerCase().split('')) {
      buffer.write(_accents[char] ?? char);
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static final _separators = RegExp(
    r'\s*(?:,|;|&|/|\bfeat\.?\b|\bft\.?\b|\bavec\b)\s*',
    caseSensitive: false,
  );

  /// Cherche d'abord le nom complet, puis chaque artiste d'un "A feat. B".
  Artist? match(String raw) {
    final full = normalize(raw);
    if (full.isEmpty) return null;
    final direct = _index[full];
    if (direct != null) return direct;
    for (final part in raw.split(_separators)) {
      final found = _index[normalize(part)];
      if (found != null) return found;
    }
    return null;
  }

  String canonicalName(String raw) => match(raw)?.name ?? raw;

  String? photoFor(String canonicalName) =>
      _index[normalize(canonicalName)]?.photoPath;
}