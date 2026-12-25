import 'package:cartarium/core/api.dart';
import 'package:cartarium/core/texts.dart';
import 'package:cartarium/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Fehler in der App: verständlicher Satz statt „(app)“', (
    t,
  ) async {
    late BuildContext context;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    final l = context.l;
    expect(errorText(context, UnsupportedError('x')), l.errorApp);
    expect(
      errorText(context, ApiException('wrong_password', 401)),
      l.err_wrong_password,
    );
    expect(errorText(context, ApiException('neu', 500)), l.errorGeneric('neu'));
  });
}
