import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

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
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    final origin = Uri.parse(widget.url).origin;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0x00000000))
      ..addJavaScriptChannel(
        'CartariumApp',
        onMessageReceived: (m) {
          final data = jsonDecode(m.message);
          if (data is Map) widget.onMessage(data.cast<String, Object?>());
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          // Nur die eigene Leserseite; Links aus Büchern öffnen nichts im Leser.
          // Kapitel liegen als blob:-Seiten in Unterrahmen.
          onNavigationRequest: (r) =>
              !r.isMainFrame || Uri.tryParse(r.url)?.origin == origin
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      )
      ..loadRequest(Uri.parse(widget.url));
    widget.onCreated(this);
  }

  @override
  void send(String cmd, [Map<String, Object?> args = const {}]) =>
      _controller.runJavaScript(
        'window.cartarium(${jsonEncode({'cmd': cmd, 'args': args})})',
      );

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}
