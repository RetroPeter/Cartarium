import 'package:flutter/widgets.dart';

import 'reader_frame_io.dart'
    if (dart.library.js_interop) 'reader_frame_web.dart'
    as impl;

/// Befehle an die Leserseite (`/reader/index.html`)
abstract interface class ReaderChannel {
  void send(String cmd, [Map<String, Object?> args = const {}]);
}

/// Bettet die Leserseite ein: im Browser als Rahmen, in der App als WebView.
/// Nachrichten der Seite kommen als Map mit `type` an.
Widget readerFrame({
  required String url,
  required void Function(ReaderChannel) onCreated,
  required void Function(Map<String, Object?>) onMessage,
}) => impl.ReaderFrame(url: url, onCreated: onCreated, onMessage: onMessage);
