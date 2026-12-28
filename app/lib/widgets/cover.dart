import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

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

/// Bild mit seiner Größe in Pixeln, damit es ganz gezeigt werden kann
typedef _Cover = ({Uint8List bytes, Size size});

/// Größe eines Bilds in Pixeln; `null`, wenn es sich nicht dekodieren lässt
Future<Size?> imageSize(Uint8List bytes) async {
  try {
    // Dekodieren geht auch im Browser
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    final size = Size(image.width.toDouble(), image.height.toDouble());
    image.dispose();
    codec.dispose();
    return size;
  } catch (_) {
    return null;
  }
}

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
    this.full = false,
  });

  final int bookId;
  final String title;
  final String author;
  final bool hasCover;
  final double? width;

  /// Hörbücher haben quadratische Cover.
  final bool square;

  /// Die große Fassung (bis 1600 × 2400) statt der kleinen für Listen: dort, wo das
  /// Cover groß zu sehen ist (Buchseite, Player, Vergrößern)
  final bool full;

  @override
  Widget build(BuildContext context) {
    final placeholder = _Placeholder(title: title, author: author);
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: square ? 1 : 2 / 3,
        child: hasCover
            ? _image(context, full, placeholder)
            : _framed(placeholder),
      ),
    );
  }

  Widget _image(
    BuildContext context,
    bool full,
    Widget placeholder,
  ) => FutureBuilder<_Cover?>(
    future: _cover(context, bookId, full: full),
    builder: (context, snap) {
      final cover = snap.data;
      if (cover == null) {
        // Bis die große Fassung da ist, steht die kleine (meist schon aus der Liste)
        return full
            ? _image(context, false, placeholder)
            : _framed(placeholder);
      }
      // Ganzes Cover im Rahmen, unten bündig; der Rest bleibt Hintergrund
      return Align(
        alignment: Alignment.bottomCenter,
        child: AspectRatio(
          aspectRatio: cover.size.aspectRatio,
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

  /// Größe des gespeicherten Covers in Pixeln, also der großen Fassung
  /// (aus demselben Zwischenspeicher)
  static Future<Size?> sizeOf(BuildContext context, int bookId) async =>
      (await _cover(context, bookId, full: true))?.size;

  static Future<_Cover?> _cover(
    BuildContext context,
    int bookId, {
    required bool full,
  }) {
    final repo = context.repo;
    // Die Buchnummer steht am Ende, so findet `forgetCover` beide Fassungen
    final key =
        '${context.app.session.api.baseUrl}${full ? ':full' : ''}:$bookId';
    return _cache.get(key, () async {
      try {
        final bytes = Uint8List.fromList(await repo.cover(bookId, full: full));
        final size = await imageSize(bytes);
        return size == null ? null : (bytes: bytes, size: size);
      } catch (_) {
        return null;
      }
    });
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
