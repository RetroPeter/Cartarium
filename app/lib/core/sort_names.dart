/// Reihenfolge für Titel und Namen wie auf dem Server (Sortierfolge FOLDED in
/// `server/src/collate.rs`): Groß- und Kleinschreibung und Akzente zählen nicht,
/// ä steht bei a, ß bei ss. Erst bei sonst gleichen Namen entscheidet die Schreibweise.
int compareNames(String a, String b) {
  final byLetters = _letters(a).compareTo(_letters(b));
  return byLetters != 0 ? byLetters : a.compareTo(b);
}

String _letters(String s) => s.toLowerCase().split('').map(_base).join();

/// Einzeln stehende Akzente (zerlegte Schreibweise, etwa aus Dateinamen vom Mac) fallen weg
String _base(String c) {
  final code = c.codeUnitAt(0);
  return code >= 0x300 && code <= 0x36f ? '' : _bases[c] ?? c;
}

const _variants = {
  'a': 'àáâãäåāăą',
  'ae': 'æ',
  'c': 'çćč',
  'd': 'ďđ',
  'e': 'èéêëēėęě',
  'g': 'ğ',
  'i': 'ìíîïīı',
  'l': 'ł',
  'n': 'ñńň',
  'o': 'òóôõöøōő',
  'oe': 'œ',
  'r': 'ř',
  's': 'śšş',
  'ss': 'ß',
  't': 'ť',
  'u': 'ùúûüūůű',
  'y': 'ýÿ',
  'z': 'źżž',
};

final _bases = {
  for (final e in _variants.entries)
    for (final c in e.value.split('')) c: e.key,
};
