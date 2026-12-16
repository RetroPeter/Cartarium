import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/repository.dart';
import '../core/scope.dart';
import '../theme/skin.dart';

/// Zwischenspeicher für Cover im Arbeitsspeicher; die ältesten fallen zuerst heraus.
class _CoverCache {
  static const _max = 300;
  final _items = <String, Future<_Cover?>>{};

  Future<_Cover?> get(String key, Future<_Cover?> Function() load) {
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

/// Bild mit seinem Seitenverhältnis (Breite / Höhe), damit es ganz gezeigt werden kann
typedef _Cover = ({Uint8List bytes, double aspect});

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
        : FutureBuilder<_Cover?>(
            future: _cache.get(
              '${context.app.session.api.baseUrl}:$bookId',
              () => _load(context.repo),
            ),
            builder: (context, snap) {
              final cover = snap.data;
              if (cover == null) return _framed(placeholder);
              // Ganzes Cover im Rahmen, unten bündig; der Rest bleibt Hintergrund
              return Align(
                alignment: Alignment.bottomCenter,
                child: AspectRatio(
                  aspectRatio: cover.aspect,
                  child: _framed(
                    Image.memory(
                      cover.bytes,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      semanticLabel: title,
                    ),
                  ),
                ),
              );
            },
          );
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: square ? 1 : 2 / 3,
        child: hasCover ? child : _framed(child),
      ),
    );
  }

  /// Schatten und runde Ecken um das sichtbare Bild
  static Widget _framed(Widget child) => DecoratedBox(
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
    child: ClipRRect(borderRadius: BorderRadius.circular(4), child: child),
  );

  Future<_Cover?> _load(Repository repo) async {
    try {
      final bytes = Uint8List.fromList(await repo.cover(bookId));
      // Einmal dekodieren für das Seitenverhältnis (geht auch im Browser)
      final codec = await ui.instantiateImageCodec(bytes);
      final image = (await codec.getNextFrame()).image;
      final aspect = image.width / image.height;
      image.dispose();
      codec.dispose();
      return (bytes: bytes, aspect: aspect);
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
