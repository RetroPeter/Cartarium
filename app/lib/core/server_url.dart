/// Adressen zum Ausprobieren: ohne Angabe erst https, dann http; mit Angabe nur die eingegebene.
/// Übrig bleibt nur, was [serverAllowed] zulässt, notfalls nichts.
List<String> serverCandidates(String input) {
  final text = input.trim().replaceAll(RegExp(r'/+$'), '');
  if (text.isEmpty) return [];
  final urls = text.contains('://')
      ? [text]
      : ['https://$text', 'http://$text'];
  return urls.where(serverAllowed).toList();
}

/// https immer, http nur zu Adressen im lokalen Netz. Dieselbe Regel gilt in allen Apps;
/// ihre Fälle stehen in `testdata/server-addresses.json`.
bool serverAllowed(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return false;
  return uri.scheme == 'https' ||
      (uri.scheme == 'http' && isLocalHost(uri.host));
}

/// Lokales Netz: private und Link-Local-Adressen, der Bereich von VPN-Diensten (100.64.0.0/10),
/// Namen ohne Punkt und die üblichen Endungen im Heimnetz. Geprüft wird nur die Schreibweise;
/// wohin ein Name auflöst, weiß die App nicht.
bool isLocalHost(String rawHost) {
  var host = rawHost.trim().toLowerCase();
  if (host.startsWith('[') && host.endsWith(']')) {
    host = host.substring(1, host.length - 1);
  }
  host = host.replaceAll(RegExp(r'\.+$'), '');
  if (host.isEmpty) return false;
  if (host.contains(':')) {
    if (host == '::1') return true;
    // fc00::/7 (privat) und fe80::/10 (Link-Local)
    final first = int.tryParse(host.split(':').first, radix: 16);
    return first != null &&
        (first & 0xfe00 == 0xfc00 || first & 0xffc0 == 0xfe80);
  }
  final parts = host.split('.');
  if (parts.last.startsWith(RegExp('[0-9]'))) {
    // Eine IPv4-Adresse hat vier Dezimalzahlen ohne führende Null. Alles andere, das auf eine
    // Zahl endet (134744072, 0x08080808, 192.168.1), ist eine Adresse in anderer Schreibweise.
    final n = [
      for (final p in parts)
        RegExp(r'^(0|[1-9]\d{0,2})$').hasMatch(p) ? int.parse(p) : 256,
    ];
    if (n.length != 4 || n.any((v) => v > 255)) return false;
    return n[0] == 10 ||
        n[0] == 127 ||
        (n[0] == 172 && n[1] >= 16 && n[1] <= 31) ||
        (n[0] == 192 && n[1] == 168) ||
        (n[0] == 169 && n[1] == 254) ||
        (n[0] == 100 && n[1] >= 64 && n[1] <= 127);
  }
  // Ein Name ohne Punkt beginnt mit einem Buchstaben
  if (parts.length == 1) return host.startsWith(RegExp('[a-z]'));
  return const ['.local', '.lan', '.home.arpa', '.internal'].any(host.endsWith);
}
