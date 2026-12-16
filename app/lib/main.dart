import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'audio/audio_handler.dart';
import 'core/app_settings.dart';
import 'core/scope.dart';
import 'core/session.dart';
import 'l10n/app_localizations.dart';
import 'offline/offline_page.dart';
import 'pages/login_page.dart';
import 'pages/shell.dart';
import 'theme/skin.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final (session, settings) = await (Session.load(), AppSettings.load()).wait;
  await PlayerAudioHandler.init();
  runApp(CartariumApp(session: session, settings: settings));
}

class CartariumApp extends StatelessWidget {
  const CartariumApp({
    super.key,
    required this.session,
    required this.settings,
  });

  final Session session;
  final AppSettings settings;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([session, settings]),
    builder: (context, _) {
      final appearance = settings.appearance;
      return AppScope(
        session: session,
        settings: settings,
        child: MaterialApp(
          title: 'Cartarium',
          debugShowCheckedModeBanner: false,
          theme: Skin.light.toTheme(),
          darkTheme: (appearance == Appearance.oled ? Skin.oled : Skin.dark)
              .toTheme(),
          themeMode: switch (appearance) {
            Appearance.system => ThemeMode.system,
            Appearance.light => ThemeMode.light,
            Appearance.dark || Appearance.oled => ThemeMode.dark,
          },
          locale: settings.locale,
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [
            L.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // Ein Wechsel der Anmeldung baut alles neu auf, damit keine Daten des vorigen Kontos bleiben.
          home: session.signedIn
              ? Shell(key: ValueKey(session.user!.id))
              : session.offlineMode
              ? const OfflinePage(standalone: true)
              : const LoginPage(),
        ),
      );
    },
  );
}
