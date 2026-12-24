/// Ein Fehler des Servers: nur ein fester Code, die Oberfläche übersetzt ihn.
class ApiException implements Exception {
  ApiException(this.code, [this.status]);

  /// `network`, wenn der Server gar nicht antwortet; `wrong_server`, wenn dort etwas anderes läuft
  final String code;
  final int? status;

  @override
  String toString() => 'ApiException($code, $status)';
}
