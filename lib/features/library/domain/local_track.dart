class LocalTrack {
  const LocalTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.path,
    this.genre,
    this.dateAdded,
    this.artworkPath,
    this.albumArtist,
  });

  final int id;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final String path;
  final String? genre;
  final DateTime? dateAdded;
  final String? artworkPath;
  final String? albumArtist;
}
