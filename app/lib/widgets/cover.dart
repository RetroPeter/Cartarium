import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/repository.dart';
import '../core/scope.dart';
import '../theme/skin.dart';

/// Zwischenspeicher für Cover im Arbeitsspeicher; die ältesten fallen zuerst heraus.
class _CoverCache {
  static const _max = 300;
  final _items = <String, Future<Uint8List?>>{};

  Future<Uint8List?> get(String key, Future<Uint8List?> Function() load) {
    final hit = _items.remove(key);
    if (hit != null) return _items[key] = hit;
    if (_items.length >= _max) _items.remove(_items.keys.first);
    // Fehlgeschlagene Ladeversuche nicht behalten, damit sie später erneut versucht werden
    return _items[key] = load().then((v) {
      if (v == null) _items.remove(key);
      return v;
    });
  }

  void evict(int bookId) =>
      _items.removeWhere((k, _) => k.endsWith(':$bookId'));
}

final _cache = _CoverCache();

/// Nach einem neuen Cover das alte vergessen.
void forgetCover(int bookId) => _cache.evict(bookId);

/// Cover eines Buchs. Ohne Cover (oder solange es lädt) zeigt es ein gestaltetes Ersatzcover
/// mit Titel und Autor, wie in den Entwürfen.
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.bookId,
    required this.title,
    required this.author,
    required this.hasCover,
    this.width,
    this.square = false,
  });

  final int bookId;
  final String title;
  final String author;
  final bool hasCover;
  final double? width;

  /// Hörbücher haben quadratische Cover.
  final bool square;

  @override
  Widget build(BuildContext context) {
    final placeholder = _Placeholder(title: title, author: author);
    final child = !hasCover
        ? placeholder
        : FutureBuilder<Uint8List?>(
            future: _cache.get(
              '${context.app.session.api.baseUrl}:$bookId',
              () => _load(context.repo),
            ),
            builder: (context, snap) {
              final bytes = snap.data;
              if (bytes == null) return placeholder;
              return Image.memory(
                bytes,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                semanticLabel: title,
              );
            },
          );
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: square ? 1 : 2 / 3,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            boxShadow: const [
              BoxShadow(
                color: Color(0x59000000),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: child,
          ),
        ),
      ),
    );
  }

  Future<Uint8List?> _load(Repository repo) async {
    try {
      return Uint8List.fromList(await repo.cover(bookId));
    } catch (_) {
      return null;
    }
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.title, required this.author});

  final String title;
  final String author;

  // Gedeckte Leinenfarben der Entwürfe; der Titel bestimmt, welche.
  static const _colors = [
    Color(0xFF31445E),
    Color(0xFF2F4A3A),
    Color(0xFF7A4E19),
    Color(0xFF4A2E4F),
    Color(0xFF3D3A36),
    Color(0xFF1F4B4F),
    Color(0xFF5A2323),
    Color(0xFF2E3B55),
  ];

  @override
  Widget build(BuildContext context) {
    final color = _colors[title.hashCode.abs() % _colors.length];
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return ColoredBox(
          color: color,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Falz am Buchrücken
              Positioned(
                left: w * .06,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 1,
                  color: Colors.white.withValues(alpha: .18),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(w * .14, w * .1, w * .1, w * .1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 5,
                        overflow: TextOverflow.fade,
                        style: TextStyle(
                          fontFamily: 'Cinzel',
                          fontWeight: FontWeight.w600,
                          fontSize: (w * .13).clamp(7, 28),
                          height: 1.15,
                          color: Skin.coverText,
                        ),
                      ),
                    ),
                    Text(
                      author,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: (w * .08).clamp(6, 14),
                        color: Skin.coverText.withValues(alpha: .75),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
