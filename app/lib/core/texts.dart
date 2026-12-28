import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'api.dart';

extension Texts on BuildContext {
  L get l => L.of(this);
}

/// Übersetzt einen Fehler des Servers in einen Satz für die Oberfläche.
String errorText(BuildContext context, Object error) {
  final l = context.l;
  if (error is! ApiException) {
    // Kein Fehler des Servers, sondern einer in der App: Einzelheiten für die Suche
    debugPrint('Cartarium: $error');
    return kIsWeb ? l.errorAppWeb : l.errorApp;
  }
  return switch (error.code) {
    'network' => l.errorNetwork,
    'wrong_server' => l.err_wrong_server,
    'invalid_credentials' => l.err_invalid_credentials,
    'too_many_attempts' => l.err_too_many_attempts,
    'unauthorized' => l.err_unauthorized,
    'forbidden' => l.err_forbidden,
    'comic_unreadable' => l.err_comic_unreadable,
    'library_scanning' => l.err_library_scanning,
    'already_exists' => l.err_already_exists,
    'already_set_up' => l.err_already_set_up,
    'password_too_short' => l.err_password_too_short,
    'password_too_long' => l.err_password_too_long,
    'wrong_password' => l.err_wrong_password,
    'password_change_disabled' => l.err_password_change_disabled,
    'invalid_username' => l.err_invalid_username,
    'path_not_found' => l.err_path_not_found,
    'books_root_missing' => l.err_books_root_missing,
    'path_outside_books' => l.err_path_outside_books,
    'paths_required' => l.err_paths_required,
    'name_required' => l.err_name_required,
    'cannot_delete_self' => l.err_cannot_delete_self,
    'cannot_demote_self' => l.err_cannot_demote_self,
    'provider_unavailable' => l.err_provider_unavailable,
    'provider_paused' => l.err_provider_paused,
    'write_failed' => l.err_write_failed,
    'unsupported_file' || 'unsupported_format' => l.err_unsupported_file,
    'email_not_configured' => l.err_email_not_configured,
    'email_failed' => l.err_email_failed,
    'oidc_failed' ||
    'oidc_state_invalid' ||
    'invalid_code' => l.err_oidc_failed,
    'book_not_found' => l.err_book_not_found,
    'inbox_not_configured' => l.err_inbox_not_configured,
    'inbox_item_not_found' => l.err_inbox_item_not_found,
    'import_failed' => l.err_import_failed,
    'wrong_library_kind' => l.err_wrong_library_kind,
    'upload_failed' => l.err_upload_failed,
    'library_not_found' => l.err_library_not_found,
    'unsupported_font' => l.err_unsupported_font,
    'font_not_found' => l.err_font_not_found,
    'backup_not_found' => l.err_backup_not_found,
    'invalid_name' => l.err_invalid_name,
    'network_not_allowed' => l.err_network_not_allowed,
    'http_not_local' => l.err_http_not_local,
    'invalid_server_url' => l.err_invalid_server_url,
    'certificate' => l.err_certificate,
    'invalid_email' => l.err_invalid_email,
    'provider_disabled' => l.err_provider_disabled,
    'provider_not_configured' => l.err_provider_not_configured,
    'delete_failed' => l.err_delete_failed,
    'saved_not_written' => l.err_saved_not_written,
    'name_not_found' => l.err_name_not_found,
    final code => l.errorGeneric(code),
  };
}

/// Erscheinungsdatum in der Sprache der App: „11.03.2026“ oder „Mar 11, 2026“.
/// Nur Jahr oder Jahr-Monat bleiben, wie sie sind.
String displayDate(L l, String value) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value.trim());
  final date = m == null ? null : DateTime.tryParse('${m[1]}-${m[2]}-${m[3]}');
  if (date == null) return value;
  return l.localeName.startsWith('de')
      ? DateFormat('dd.MM.yyyy').format(date)
      : DateFormat.yMMMd(l.localeName).format(date);
}

/// „10 h 23 min“ oder „45 min“
String formatDuration(Duration d) => d.inHours > 0
    ? '${d.inHours} h ${d.inMinutes.remainder(60)} min'
    : '${d.inMinutes} min';
