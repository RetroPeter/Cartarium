import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../widgets/common.dart';

/// Eigene Schriften für den Leser: hochladen (TTF, OTF, WOFF, WOFF2) und löschen.
/// Ausgewählt werden sie in den Lese-Einstellungen.
class FontsPage extends StatefulWidget {
  const FontsPage({super.key});

  @override
  State<FontsPage> createState() => _FontsPageState();
}

class _FontsPageState extends State<FontsPage> {
  int _generation = 0;

  void _refresh() => setState(() => _generation++);

  Future<void> _upload() async {
    final l = context.l;
    final repo = context.repo;
    final picked = await FilePicker.pickFiles();
    if (!mounted) return;
    for (final file in picked) {
      final length = await file.length();
      if (length == null || !mounted) return;
      // Name ohne Endung, z. B. „Literata“
      final name = file.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
      if (!await run(
        context,
        () => repo.uploadFont(name, file.readAsByteStream(), length),
        success: l.uploaded(file.name),
      ))
        break;
    }
    if (picked.isNotEmpty) _refresh();
  }

  Future<void> _delete(ReaderFontFile font) async {
    final l = context.l;
    final repo = context.repo;
    if (!await confirm(
          context,
          l.deleteFontConfirm(font.name),
          action: l.delete,
          danger: true,
        ) ||
        !mounted)
      return;
    if (await run(context, () => repo.deleteFont(font.id))) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.ownFonts),
        actions: [
          IconButton(
            tooltip: l.uploadFont,
            icon: const Icon(Icons.upload_file),
            onPressed: _upload,
          ),
        ],
      ),
      body: Loader<List<ReaderFontFile>>(
        key: ValueKey(_generation),
        load: () => context.repo.fonts(),
        builder: (context, fonts, _) => fonts.isEmpty
            ? EmptyView(l.noFonts)
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final f in fonts)
                    ListTile(
                      leading: const Icon(Icons.font_download_outlined),
                      title: Text(f.name),
                      trailing: IconButton(
                        tooltip: l.delete,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _delete(f),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
