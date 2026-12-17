import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/book_tiles.dart';
import '../widgets/common.dart';

/// Alle eigenen Markierungen, Notizen und Lesezeichen, nach Büchern geordnet.
class NotebookPage extends StatelessWidget {
  const NotebookPage({super.key});

  Future<void> _export(BuildContext context) => run(context, () async {
    final bytes = await context.repo.notebookMarkdown();
    await FilePicker.saveFile(
      fileName: 'Notizbuch.md',
      bytes: Uint8List.fromList(bytes),
    );
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.notebook),
        actions: [
          IconButton(
            tooltip: l.exportMarkdown,
            icon: const Icon(Icons.download_outlined),
            onPressed: () => _export(context),
          ),
        ],
      ),
      body: Loader<List<NotebookBook>>(
        load: context.repo.notebook,
        builder: (context, books, reload) {
          if (books.isEmpty) return EmptyView(l.notebookEmpty);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final b in books) ...[
                InkWell(
                  onTap: () => openBook(context, b.bookId, onChanged: reload),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 8),
                    child: SectionHeading(b.title),
                  ),
                ),
                for (final a in b.annotations)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    decoration: BoxDecoration(
                      color: skin.panel,
                      borderRadius: BorderRadius.circular(10),
                      border: Border(
                        left: BorderSide(
                          color: _color(a) ?? skin.accent,
                          width: 4,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              switch (a.kind) {
                                AnnotationKind.bookmark => Icons.bookmark,
                                AnnotationKind.note =>
                                  Icons.sticky_note_2_outlined,
                                AnnotationKind.highlight => Icons.format_quote,
                              },
                              size: 16,
                              color: skin.muted,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              MaterialLocalizations.of(
                                context,
                              ).formatMediumDate(
                                DateTime.fromMillisecondsSinceEpoch(
                                  a.createdAt * 1000,
                                ),
                              ),
                              style: TextStyle(color: skin.muted, fontSize: 12),
                            ),
                          ],
                        ),
                        if (a.text?.isNotEmpty ?? false) ...[
                          const SizedBox(height: 6),
                          SelectableText(
                            a.text!,
                            style: TextStyle(
                              fontFamily: 'EB Garamond',
                              fontSize: 17,
                              height: 1.45,
                              color: skin.body,
                            ),
                          ),
                        ],
                        if (a.note?.isNotEmpty ?? false) ...[
                          const SizedBox(height: 6),
                          SelectableText(a.note!),
                        ],
                      ],
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Markierungsfarbe als `#rrggbb`
  static Color? _color(Annotation a) {
    final hex = a.color;
    if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);
  }
}
