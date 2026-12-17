class LocalVideo {
  const LocalVideo({
    required this.id,
    required this.title,
    required this.duration,
    required this.path,
    required this.size,
    this.width = 0,
    this.height = 0,
    this.folder,
    this.dateAdded,
  });

  final int id;
  final String title;
  final Duration duration;
  final String path;
  final int size; // octets
  final int width;
  final int height;
  final String? folder; // dossier d'origine (Camera, Download, WhatsApp…)
  final DateTime? dateAdded;

  bool get isPortrait => width > 0 && height > width;

  String get sizeLabel {
    const mb = 1024 * 1024;
    if (size >= 1024 * mb) return '${(size / (1024 * mb)).toStringAsFixed(1)} Go';
    if (size >= mb) return '${(size / mb).toStringAsFixed(0)} Mo';
    return '${(size / 1024).toStringAsFixed(0)} Ko';
  }
}