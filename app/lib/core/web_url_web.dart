import 'package:web/web.dart' as web;

/// Liest den Einmal-Code der OIDC-Rückkehr aus der Adresse und entfernt ihn,
/// damit er nicht im Verlauf oder in Lesezeichen landet.
String? takeOidcCodeFromUrl() {
  final code = Uri.base.queryParameters['code'];
  if (code != null)
    web.window.history.replaceState(
      null,
      '',
      Uri.base.replace(queryParameters: {}).path,
    );
  return code;
}
