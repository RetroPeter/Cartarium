/// Überschneiden sich zwei Ordner (gleich, oder einer liegt im anderen), liest der
/// Server die Bücher darin für beide Bibliotheken ein: sie stehen dann doppelt da.
bool foldersOverlap(String a, String b) {
  final x = _trim(a), y = _trim(b);
  return x == y || x.startsWith('$y/') || y.startsWith('$x/');
}

/// Name der ersten Bibliothek aus [others] (Name → Ordner), mit der sich [path] überschneidet.
String? overlappingLibrary(
  String path,
  Iterable<(String, List<String>)> others,
) {
  for (final (name, paths) in others) {
    if (paths.any((p) => foldersOverlap(path, p))) return name;
  }
  return null;
}

String _trim(String p) =>
    p.length > 1 && p.endsWith('/') ? p.substring(0, p.length - 1) : p;
