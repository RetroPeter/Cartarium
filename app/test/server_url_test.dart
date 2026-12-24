import 'dart:convert';
import 'dart:io';

import 'package:cartarium/core/server_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gemeinsame Testadressen (in allen Projekten dieselbe Datei)', () {
    final list =
        jsonDecode(File('../testdata/server-addresses.json').readAsStringSync())
            as Map<String, dynamic>;
    for (final {'host': String host, 'local': bool local}
        in list['hosts'] as List) {
      expect(isLocalHost(host), local, reason: host);
    }
    for (final {'url': String url, 'allowed': bool allowed}
        in list['urls'] as List) {
      expect(serverAllowed(url), allowed, reason: url);
    }
    for (final {'input': String input, 'urls': List urls}
        in list['candidates'] as List) {
      expect(serverCandidates(input), urls, reason: input);
    }
  });

  test('unverschlüsselt nur ins eigene Netz', () {
    for (final host in [
      'localhost', '127.0.0.1', '10.0.2.2', '172.16.0.5', '172.31.255.1',
      '192.168.1.10', '169.254.1.1', '100.64.0.1', 'nas', 'nas.local',
      'NAS.Lan.', 'nas2', '[::1]', '[fd12:3456::1]', '[fe80::1]', //
    ]) {
      expect(isLocalHost(host), isTrue, reason: host);
    }
    for (final host in [
      'example.org', '172.32.0.1', '172.15.0.1', '192.169.1.1', '8.8.8.8',
      '100.128.0.1', '[2001:db8::1]', '300.1.1.1', 'local.example.org', '',
      // Andere Schreibweisen von 8.8.8.8 und 8.0.0.1 sind keine Gerätenamen
      '134744072', '0x08080808', '0X8080808', '010.0.0.1', '8.8',
      // Ein Name ohne Punkt beginnt mit einem Buchstaben (wie in allen Apps)
      '0815nas', //
    ]) {
      expect(isLocalHost(host), isFalse, reason: host);
    }
  });

  test('ohne Angabe zuerst https, http nur lokal', () {
    expect(serverCandidates('192.168.1.5:6060/'), [
      'https://192.168.1.5:6060',
      'http://192.168.1.5:6060',
    ]);
    expect(serverCandidates(' buch.example.org '), [
      'https://buch.example.org',
    ]);
    expect(serverCandidates('http://nas:6060'), ['http://nas:6060']);
    expect(serverCandidates('https://8.8.8.8'), ['https://8.8.8.8']);
    expect(serverCandidates('http://[fd00::5]:6060'), [
      'http://[fd00::5]:6060',
    ]);
  });

  test('http zu einer öffentlichen Adresse: keine Adresse bleibt übrig', () {
    for (final input in [
      'http://example.org',
      'http://8.8.8.8:6060',
      'ftp://nas',
      '',
    ]) {
      expect(serverCandidates(input), isEmpty, reason: input);
    }
  });
}
