/// Außerhalb des Browsers gibt es keine Rückkehr per Adresse.
String? takeOidcCodeFromUrl() => null;

/// Außerhalb des Browsers verschlüsselt immer der Schlüsselspeicher des Systems.
bool get secureContext => true;
