import 'api.dart';

/// Adressen, unter denen die App einen Server sucht, in dieser Reihenfolge.
///
/// Ohne Angabe zuerst `https://`, danach `http://`. Unverschlüsselt geht es nur
/// ins eigene Netz: `http://` zu einer öffentlichen Adresse wird abgelehnt.
List<String> serverCandidates(String input) {
  final text = input.trim().replaceAll(RegExp(r'/+$'), '');
  final typed = text.contains('://');
  final urls = typed ? [text] : ['https://$text', 'http://$text'];
  final allowed = urls.where(serverAllowed).toList();
  if (allowed.isEmpty) {
    throw ApiException(typed ? 'http_not_local' : 'invalid_server_url');
  }
  return allowed;
}

/// `https://` überall, `http://` nur zu einer Adresse im eigenen Netz
bool serverAllowed(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return false;
  return uri.scheme == 'https' || uri.scheme == 'http' && isLocalHost(uri.host);
}

/// Eigenes Netz: private und Link-Local-Adressen, der Bereich von VPN-Diensten
/// (100.64.0.0/10), Namen ohne Punkt und die üblichen Heimnetz-Endungen.
/// Geprüft wird nur die Schreibweise; wohin ein Name auflöst, weiß die App nicht.
bool isLocalHost(String rawHost) {
  var host = rawHost.trim().toLowerCase();
  if (host.startsWith('[') && host.endsWith(']')) {
    host = host.substring(1, host.length - 1);
  }
  host = host.replaceAll(RegExp(r'\.+$'), '');
  if (host.isEmpty) return false;
  if (host.contains(':')) {
    if (host == '::1') return true;
    final first = int.tryParse(host.split(':').first, radix: 16);
    if (first == null) return false;
    // fc00::/7 (privat) und fe80::/10 (Link-Local)
    return first & 0xfe00 == 0xfc00 || first & 0xffc0 == 0xfe80;
  }
  // Führende Nullen liest das System als Oktalzahl: 010.0.0.1 ist 8.0.0.1
  if (RegExp(r'(^|\.)0\d').hasMatch(host) && !host.contains(RegExp('[a-z]'))) {
    return false;
  }
  final parts = host.split('.');
  if (parts.length == 4 && parts.every(RegExp(r'^\d+$').hasMatch)) {
    final n = parts.map(int.parse).toList();
    if (n.any((v) => v > 255)) return false;
    return n[0] == 10 ||
        n[0] == 127 ||
        n[0] == 172 && n[1] >= 16 && n[1] <= 31 ||
        n[0] == 192 && n[1] == 168 ||
        n[0] == 169 && n[1] == 254 ||
        n[0] == 100 && n[1] >= 64 && n[1] <= 127;
  }
  // 134744072 und 0x08080808 sind Schreibweisen von 8.8.8.8, keine Gerätenamen
  final number = RegExp(r'^(\d+|0x[0-9a-f]*)$').hasMatch(host);
  return parts.length == 1 && !number ||
      const ['.local', '.lan', '.home.arpa', '.internal'].any(host.endsWith);
}
