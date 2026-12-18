import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'reader_frame.dart';

class ReaderFrame extends StatefulWidget {
  const ReaderFrame({
    super.key,
    required this.url,
    required this.onCreated,
    required this.onMessage,
  });

  final String url;
  final void Function(ReaderChannel) onCreated;
  final void Function(Map<String, Object?>) onMessage;

  @override
  State<ReaderFrame> createState() => _ReaderFrameState();
}

class _ReaderFrameState extends State<ReaderFrame> implements ReaderChannel {
  web.HTMLIFrameElement? _frame;
  late final JSFunction _listener = _onMessage.toJS;

  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', _listener);
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  void _onMessage(web.MessageEvent event) {
    // Nur Nachrichten des eigenen Rahmens, nicht anderer Fenster
    final frame = _frame;
    if (frame == null || event.origin != web.window.location.origin) return;
    if (event.source != frame.contentWindow) return;
    final data = event.data.dartify();
    if (data is Map && data['cartarium'] == true)
      widget.onMessage(data.cast<String, Object?>());
  }

  @override
  void send(String cmd, [Map<String, Object?> args = const {}]) {
    _frame?.contentWindow?.postMessage(
      {'cmd': cmd, 'args': args}.jsify(),
      web.window.location.origin.toJS,
    );
  }

  /// Liegt ein Blatt oder Dialog über dem Leser, nimmt der Rahmen keine Klicks an;
  /// sonst landen sie im Buch statt im Blatt darüber.
  String _pointerEvents(BuildContext context) =>
      ModalRoute.of(context)?.isCurrent ?? true ? '' : 'none';

  @override
  Widget build(BuildContext context) {
    _frame?.style.pointerEvents = _pointerEvents(context);
    return HtmlElementView.fromTagName(
      tagName: 'iframe',
      onElementCreated: (element) {
        final frame = element as web.HTMLIFrameElement
          ..src = widget.url
          ..title = 'Cartarium'
          ..style.border = 'none'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.pointerEvents = _pointerEvents(context);
        _frame = frame;
        widget.onCreated(this);
      },
    );
  }
}
