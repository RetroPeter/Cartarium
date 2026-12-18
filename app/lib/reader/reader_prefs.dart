import 'dart:ui';

import '../theme/skin.dart';

enum PageTurn { both, tap, swipe }

/// Farben des Lesers; [app] folgt Hell/Dunkel/OLED der App
enum ReaderTheme {
  app(null, null, null),
  light(Color(0xFFFFFFFF), Color(0xFF1C1C1C), Color(0xFF7A4E1D)),
  sepia(Color(0xFFF4ECD8), Color(0xFF5B4636), Color(0xFF8A5A2B)),
  gray(Color(0xFFDCDCDC), Color(0xFF222222), Color(0xFF3B5E8C)),
  dark(Color(0xFF242424), Color(0xFFDCDCDC), Color(0xFF8EB6E0)),
  black(Color(0xFF000000), Color(0xFFC8C8C8), Color(0xFFE2B567));

  const ReaderTheme(this.background, this.foreground, this.link);
  final Color? background;
  final Color? foreground;
  final Color? link;
}

enum ReaderFont {
  book(''),
  // Allgemeine Schriften des Systems: Buchseiten laufen in eigenen Rahmen ohne App-Schriften
  serif("Georgia, 'Times New Roman', serif"),
  sans('system-ui, -apple-system, Roboto, sans-serif');

  const ReaderFont(this.css);
  final String css;
}

/// Seitenbreite im Seiten-Modus (je Spalte)
enum ReaderWidth {
  narrow(560),
  medium(720),
  wide(960);

  const ReaderWidth(this.px);
  final int px;
}

/// Abstand zwischen den Spalten
enum ColumnGap {
  narrow('3%'),
  medium('6%'),
  wide('10%');

  const ColumnGap(this.css);
  final String css;
}

/// Zoom für PDF und Comics
enum FixedZoom {
  fitPage('fit-page'),
  fitWidth('fit-width'),
  fitHeight('fit-height'),
  z50('0.5'),
  z75('0.75'),
  z100('1'),
  z150('1.5'),
  z200('2');

  const FixedZoom(this.css);
  final String css;
}

/// Einstellungen des Lesers; gelten für alle Bücher oder für ein einzelnes und werden
/// über den Server auf alle Geräte verteilt.
class ReaderPrefs {
  const ReaderPrefs({
    this.fontSize = 100,
    this.lineHeight = 1.5,
    this.justify = true,
    this.hyphenate = true,
    this.scrolled = false,
    this.pageTurn = PageTurn.both,
    this.theme = ReaderTheme.app,
    this.font = ReaderFont.book,
    this.width = ReaderWidth.medium,
    this.columns = 2,
    this.gap = ColumnGap.medium,
    this.zoom = FixedZoom.fitPage,
    this.spread = true,
    this.spreadCover = true,
    this.strip = false,
    this.pdfStrip = false,
    this.rtl = false,
    this.slideshowSeconds = 5,
    this.customFont,
  });

  /// Auswahl für die Diashow
  static const slideshowChoices = [3, 5, 10, 15, 30];

  factory ReaderPrefs.fromJson(Map<String, Object?> j) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.asNameMap()[name] ?? fallback;
    const d = ReaderPrefs();
    return ReaderPrefs(
      fontSize: (j['fontSize'] as num?)?.toInt().clamp(70, 200) ?? d.fontSize,
      lineHeight:
          (j['lineHeight'] as num?)?.toDouble().clamp(1.0, 2.2) ?? d.lineHeight,
      justify: j['justify'] as bool? ?? d.justify,
      hyphenate: j['hyphenate'] as bool? ?? d.hyphenate,
      scrolled: j['scrolled'] as bool? ?? d.scrolled,
      pageTurn: pick(PageTurn.values, j['pageTurn'], d.pageTurn),
      theme: pick(ReaderTheme.values, j['theme'], d.theme),
      font: pick(ReaderFont.values, j['font'], d.font),
      width: pick(ReaderWidth.values, j['width'], d.width),
      // Früher nur ein Schalter „zwei Spalten“
      columns:
          (j['columns'] as num?)?.toInt().clamp(1, 3) ??
          (j['twoColumns'] == false ? 1 : d.columns),
      gap: pick(ColumnGap.values, j['gap'], d.gap),
      zoom: pick(FixedZoom.values, j['zoom'], d.zoom),
      spread: j['spread'] as bool? ?? d.spread,
      spreadCover: j['spreadCover'] as bool? ?? d.spreadCover,
      strip: j['strip'] as bool? ?? d.strip,
      pdfStrip: j['pdfStrip'] as bool? ?? d.pdfStrip,
      rtl: j['rtl'] as bool? ?? d.rtl,
      slideshowSeconds: slideshowChoices.contains(j['slideshowSeconds'])
          ? j['slideshowSeconds']! as int
          : d.slideshowSeconds,
      customFont: j['customFont'] as int?,
    );
  }

  final int fontSize;
  final double lineHeight;
  final bool justify;
  final bool hyphenate;
  final bool scrolled;
  final PageTurn pageTurn;
  final ReaderTheme theme;
  final ReaderFont font;
  final ReaderWidth width;

  /// Höchstzahl der Spalten nebeneinander (breiter Bildschirm) und ihr Abstand
  final int columns;
  final ColumnGap gap;

  /// PDF und Comics
  final FixedZoom zoom;
  final bool spread;

  /// Bei Doppelseiten steht die Titelseite allein (wie im gedruckten Buch)
  final bool spreadCover;

  /// Comics untereinander statt seitenweise
  final bool strip;

  /// PDFs untereinander zum Scrollen statt seitenweise
  final bool pdfStrip;

  /// Comics von rechts nach links (Manga)
  final bool rtl;

  /// Sekunden je Seite in der Diashow (Comics)
  final int slideshowSeconds;

  /// Eigene, hochgeladene Schrift; geht vor [font]
  final int? customFont;

  Map<String, Object?> toJson() => {
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'justify': justify,
    'hyphenate': hyphenate,
    'scrolled': scrolled,
    'pageTurn': pageTurn.name,
    'theme': theme.name,
    'font': font.name,
    'width': width.name,
    'columns': columns,
    'gap': gap.name,
    'zoom': zoom.name,
    'spread': spread,
    'spreadCover': spreadCover,
    'strip': strip,
    'pdfStrip': pdfStrip,
    'rtl': rtl,
    'slideshowSeconds': slideshowSeconds,
    'customFont': customFont,
  };

  ReaderPrefs copyWith({
    int? fontSize,
    double? lineHeight,
    bool? justify,
    bool? hyphenate,
    bool? scrolled,
    PageTurn? pageTurn,
    ReaderTheme? theme,
    ReaderFont? font,
    ReaderWidth? width,
    int? columns,
    ColumnGap? gap,
    FixedZoom? zoom,
    bool? spread,
    bool? spreadCover,
    bool? strip,
    bool? pdfStrip,
    bool? rtl,
    int? slideshowSeconds,
    // Eigene Schrift abwählen geht über [font]: dann ist customFont wieder leer
    int? customFont,
  }) => ReaderPrefs(
    fontSize: fontSize ?? this.fontSize,
    lineHeight: lineHeight ?? this.lineHeight,
    justify: justify ?? this.justify,
    hyphenate: hyphenate ?? this.hyphenate,
    scrolled: scrolled ?? this.scrolled,
    pageTurn: pageTurn ?? this.pageTurn,
    theme: theme ?? this.theme,
    font: font ?? this.font,
    width: width ?? this.width,
    columns: columns ?? this.columns,
    gap: gap ?? this.gap,
    zoom: zoom ?? this.zoom,
    spread: spread ?? this.spread,
    spreadCover: spreadCover ?? this.spreadCover,
    strip: strip ?? this.strip,
    pdfStrip: pdfStrip ?? this.pdfStrip,
    rtl: rtl ?? this.rtl,
    slideshowSeconds: slideshowSeconds ?? this.slideshowSeconds,
    customFont: font != null ? customFont : customFont ?? this.customFont,
  );

  Color background(Skin skin) => theme.background ?? skin.background;

  /// Für den Leser im Browser bzw. in der WebView (siehe web/reader/reader.js)
  Map<String, Object?> toStyle(Skin skin) => {
    'background': _hex(background(skin)),
    'foreground': _hex(theme.foreground ?? skin.body),
    'link': _hex(theme.link ?? skin.accent),
    'fontSize': fontSize,
    'fontFamily': customFont != null
        ? "'cartarium-font-$customFont'"
        : font.css,
    'lineHeight': lineHeight,
    'justify': justify,
    'hyphenate': hyphenate,
    'flow': scrolled ? 'scrolled' : 'paginated',
    'maxInlineSize': width.px,
    'maxColumnCount': columns,
    'gap': gap.css,
    'pageTurn': pageTurn.name,
    'zoom': zoom.css,
    'spread': spread,
    'spreadCover': spreadCover,
    'strip': strip,
    'pdfStrip': pdfStrip,
    'rtl': rtl,
  };
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
