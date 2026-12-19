import 'package:package_info_plus/package_info_plus.dart';

/// Version der App, wie sie in pubspec.yaml steht; wird beim Start gelesen.
late final String appVersion;

Future<void> loadAppInfo() async =>
    appVersion = (await PackageInfo.fromPlatform()).version;
