import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cartarium/core/app_settings.dart';
import 'package:cartarium/core/scope.dart';
import 'package:cartarium/core/session.dart';
import 'package:cartarium/l10n/app_localizations.dart';
import 'package:cartarium/metadata/match.dart';
import 'package:cartarium/metadata/match_panel.dart';
import 'package:cartarium/metadata/match_widgets.dart';
import 'package:cartarium/theme/skin.dart';
import 'package:cartarium/widgets/cover.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Antworten des Servers auf alles, was „Online abgleichen“ lädt
const _replies = <String, Object>{
  '/api/v1/system': {
    'name': 'Cartarium Server',
    'version': '1.0.14',
    'setup_required': false,
    'oidc_enabled': false,
  },
  '/api/v1/metadata/providers': [
    // Audible ist bei E-Books anfangs abgewählt
    {'id': 'audible', 'usable': true},
    {'id': 'google', 'usable': true},
  ],
  '/api/v1/metadata/search': [
    {
      'provider': 'audible',
      'title': '115 Ideen',
      'authors': ['Vera F. Birkenbihl'],
      'narrators': ['Brigitte Carlsen'],
      'tags': ['Persönliche Entwicklung'],
      'publisher': 'ABOD',
      'language': 'de',
      'cover_url': 'https://example.org/cover.png',
    },
  ],
};

/// Chips sind am Gerät höher als mit der Maus
const _touchAndMouse = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.windows,
});

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Echte Schrift, die Ersatzschrift der Tests ist viel zu breit
    final inter = FontLoader('Inter');
    for (final weight in [400, 500, 600, 700]) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
    }
    await inter.load();
  });

  Future<void> compare(
    WidgetTester t, {
    required bool audio,
    required Size size,
    required Future<void> Function() check,
  }) async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      final http = await HttpServer.bind('127.0.0.1', 0);
      http.listen((r) {
        final body = _replies[r.uri.path];
        r.response
          ..statusCode = body == null ? 404 : 200
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(body ?? {'code': 'not_found'}));
        r.response.close();
      });
      final session = await Session.load();
      await session.connect('http://127.0.0.1:${http.port}');
      await t.pumpWidget(
        AppScope(
          session: session,
          settings: await AppSettings.load(),
          child: MaterialApp(
            locale: const Locale('de'),
            theme: Skin.light.toTheme(),
            localizationsDelegates: L.localizationsDelegates,
            supportedLocales: L.supportedLocales,
            home: Scaffold(
              body: MatchPanel(
                target: MatchTarget(
                  title: '115 Ideen',
                  authors: const ['Vera F. Birkenbihl'],
                  audiobook: audio,
                ),
                current: MatchCurrent(
                  bookId: 1,
                  hasCover: false,
                  values: {
                    'title': '115 Ideen',
                    'authors': 'Vera F. Birkenbihl',
                    if (audio) 'narrators': '',
                  },
                ),
                onApply: (_, _) {},
              ),
            ),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 60));
          await t.pump();
        }
      }

      await settle();
      // Schon in der Trefferliste: Hörbücher quadratisch, E-Books hochkant
      final hit = t.getSize(find.byType(HitCover).first);
      expect(hit.height, audio ? hit.width : hit.width * 1.5);
      await t.tap(find.text('Vergleichen'));
      await settle();
      expect(t.takeException(), isNull);
      await check();
      await http.close(force: true);
    });
  }

  Size frame(WidgetTester t, Type type) => t.getSize(
    find.descendant(of: find.byType(CoverCompare), matching: find.byType(type)),
  );

  const tablet = Size(980, 820);
  const phone = Size(360, 640);

  for (final (name, size) in [('Tablet', tablet), ('Handy', phone)]) {
    testWidgets(
      '$name: Hörbuch-Cover quadratisch, Beschriftung auf einer Linie',
      (t) async {
        await compare(
          t,
          audio: true,
          size: size,
          check: () async {
            final now = frame(t, BookCover), offered = frame(t, HitCover);
            expect(now.width, now.height);
            expect(offered, now);
            expect(
              t.getCenter(find.text('Jetzt')).dy,
              moreOrLessEquals(t.getCenter(find.text('Neues Cover')).dy),
            );
            expect(
              t.getTopLeft(find.byType(BookCover)).dy,
              t.getTopLeft(find.byType(HitCover)).dy,
            );
          },
        );
      },
    );

    testWidgets('$name: E-Book-Cover bleiben hochformatig', (t) async {
      await compare(
        t,
        audio: false,
        size: size,
        check: () async {
          final now = frame(t, BookCover);
          expect(now.height, moreOrLessEquals(now.width * 1.5));
          expect(frame(t, HitCover), now);
        },
      );
    });

    testWidgets('$name: Häkchen und Feldname auf einer Höhe', (t) async {
      await compare(
        t,
        audio: true,
        size: size,
        check: () async {
          for (final label in ['Sprecher', 'Verlag', 'Genres', 'Sprache']) {
            await t.ensureVisible(find.text(label));
            await t.pump();
            final y = t.getCenter(find.text(label)).dy;
            final gap = [
              for (final e in find.byType(Checkbox).evaluate())
                if (e.renderObject case final RenderBox box)
                  (box.localToGlobal(box.size.center(Offset.zero)).dy - y)
                      .abs(),
            ].reduce(min);
            expect(gap, lessThan(2), reason: label);
          }
          // Genres stehen als Chips daneben, am Handy darunter
          if (size == tablet) {
            expect(
              t.getCenter(find.text('Persönliche Entwicklung')).dy,
              moreOrLessEquals(t.getCenter(find.text('Genres')).dy, epsilon: 2),
            );
          }
        },
      );
    }, variant: _touchAndMouse);
  }
}
