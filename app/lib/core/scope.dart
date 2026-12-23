import 'package:flutter/widgets.dart';

import '../offline/offline_store.dart';
import 'app_settings.dart';
import 'repository.dart';
import 'session.dart';

/// Macht Sitzung, Geräte-Einstellungen und Datenzugriff überall erreichbar.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.session,
    required this.settings,
    required super.child,
  });

  final Session session;
  final AppSettings settings;

  Repository get repo => Repository(session.api);

  /// Ohne Abhängigkeit: Sitzung und Einstellungen bleiben dieselben Objekte, auf ihre
  /// Änderungen hört die App selbst. So geht der Zugriff auch in `initState`.
  static AppScope of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) =>
      session != old.session || settings != old.settings;
}

extension AppScopeContext on BuildContext {
  AppScope get app => AppScope.of(this);
  Repository get repo => AppScope.of(this).repo;
  OfflineStore? get offline => AppScope.of(this).session.offline;
}
