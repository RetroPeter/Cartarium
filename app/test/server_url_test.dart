import 'package:cartarium/core/api.dart';
import 'package:cartarium/core/server_url.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unverschlüsselt nur ins eigene Netz', () {
    for (final host in [
      'localhost', '127.0.0.1', '10.0.2.2', '172.16.0.5', '172.31.255.1',
      '192.168.1.10', '169.254.1.1', '100.64.0.1', 'nas', 'nas.local',
      'NAS.Lan.', 'nas2', '0815nas', '[::1]', '[fd12:3456::1]', '[fe80::1]', //
    ]) {
      expect(isLocalHost(host), isTrue, reason: host);
    }
    for (final host in [
      'example.org', '172.32.0.1', '172.15.0.1', '192.169.1.1', '8.8.8.8',
      '100.128.0.1', '[2001:db8::1]', '300.1.1.1', 'local.example.org', '',
      // Andere Schreibweisen von 8.8.8.8 und 8.0.0.1 sind keine Gerätenamen
      '134744072', '0x08080808', '0X8080808', '010.0.0.1', '8.8', //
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

  test('http zu einer öffentlichen Adresse wird abgelehnt', () {
    for (final (input, code) in [
      ('http://example.org', 'http_not_local'),
      ('http://8.8.8.8:6060', 'http_not_local'),
      ('ftp://nas', 'http_not_local'),
      ('', 'invalid_server_url'),
    ]) {
      expect(
        () => serverCandidates(input),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', code)),
        reason: input,
      );
    }
  });
}
