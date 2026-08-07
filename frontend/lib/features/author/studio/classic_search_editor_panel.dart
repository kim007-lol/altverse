import 'package:flutter/material.dart';

import 'package:au_reader/core/l10n/app_strings.dart';
import 'classic_search_logic.dart';
import 'classic_studio_logic.dart';

class ClassicSearchEditorPanel extends StatefulWidget {
  const ClassicSearchEditorPanel({
    super.key,
    required this.panelUid,
    required this.panel,
    required this.onPatchDoc,
  });

  final String panelUid;
  final Map<String, dynamic> panel;
  final ValueChanged<Map<String, dynamic>> onPatchDoc;

  @override
  State<ClassicSearchEditorPanel> createState() =>
      _ClassicSearchEditorPanelState();
}

class _ClassicSearchEditorPanelState extends State<ClassicSearchEditorPanel> {
  final TextEditingController _suggestionAddCtrl = TextEditingController();

  Map<String, dynamic> get _doc =>
      (widget.panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};

  @override
  void dispose() {
    _suggestionAddCtrl.dispose();
    super.dispose();
  }

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
    enabledBorder: const OutlineInputBorder(
      borderSide: BorderSide(color: Colors.white24),
    ),
    focusedBorder: const OutlineInputBorder(
      borderSide: BorderSide(color: Color(0xFFF59E0B)),
    ),
    isDense: true,
  );

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final d = ClassicSearchLogic.extractGoogleSearchDoc(_doc);
    final suggestions = (d['suggestions'] as List).cast<String>();
    final results = (d['searchResults'] as List).cast<Map<String, dynamic>>();
    final showSuggestions = d['showSuggestions'] == true;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141720),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: ValueKey('${widget.panelUid}_google_query'),
            initialValue: d['query'].toString(),
            style: const TextStyle(color: Colors.white, fontSize: 13.5),
            decoration: _dec(s.tr('Search query', 'Kata kunci pencarian')),
            onChanged: (v) => widget.onPatchDoc({'query': v}),
          ),
          const SizedBox(height: 6),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              s.tr('Show autocomplete suggestions', 'Tampilkan saran pencarian'),
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
            value: showSuggestions,
            onChanged: (v) => widget.onPatchDoc({'showSuggestions': v}),
          ),
          if (showSuggestions) ...[
            const SizedBox(height: 4),
            Text(
              s.tr(
                'Suggestions (${suggestions.length}/${ClassicSearchLogic.maxSuggestions})',
                'Saran (${suggestions.length}/${ClassicSearchLogic.maxSuggestions})',
              ),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < suggestions.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: ValueKey('${widget.panelUid}_sug_${i}_${suggestions.length}'),
                        initialValue: suggestions[i],
                        style: const TextStyle(color: Colors.white, fontSize: 12.5),
                        decoration: _dec('${s.tr('Suggestion', 'Saran')} ${i + 1}'),
                        onChanged: (v) {
                          final next = [...suggestions];
                          next[i] = v;
                          widget.onPatchDoc({'suggestions': next});
                        },
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: () {
                        final next = [...suggestions]..removeAt(i);
                        widget.onPatchDoc({'suggestions': next});
                      },
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: Color(0xFFF87171),
                      ),
                    ),
                  ],
                ),
              ),
            if (suggestions.length < ClassicSearchLogic.maxSuggestions)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _suggestionAddCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 12.5),
                      decoration: _dec(
                        s.tr('Add suggestion...', 'Tambah saran pencarian...'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () {
                      final text = _suggestionAddCtrl.text.trim();
                      if (text.isEmpty) return;
                      widget.onPatchDoc({
                        'suggestions': [...suggestions, text],
                      });
                      _suggestionAddCtrl.clear();
                    },
                    child: const Icon(Icons.add_rounded, size: 18),
                  ),
                ],
              ),
            const Divider(color: Colors.white12, height: 22),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.tr(
                  'Search Results (${results.length}/${ClassicSearchLogic.maxSearchResults})',
                  'Hasil Pencarian (${results.length}/${ClassicSearchLogic.maxSearchResults})',
                ),
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFFCD34D),
                  minimumSize: const Size(0, 48),
                ),
                onPressed: results.length >= ClassicSearchLogic.maxSearchResults
                    ? null
                    : () {
                        final next = [
                          ...results,
                          {
                            'id': ClassicStudioLogic.makeUid('sr'),
                            'siteName': 'Portal Berita',
                            'displayUrl': 'portal.example > berita > terbaru',
                            'title': 'Judul Hasil Pencarian Baru',
                            'snippet':
                                'Ringkasan singkat isi halaman yang muncul di bawah tautan pencarian.',
                            'time': '2 jam lalu',
                          },
                        ];
                        widget.onPatchDoc({'searchResults': next});
                      },
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(s.tr('Add result', 'Tambah hasil')),
              ),
            ],
          ),
          for (var i = 0; i < results.length; i++) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1E2A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.tr('Result', 'Hasil')} #${i + 1}',
                          style: const TextStyle(
                            color: Color(0xFFFCD34D),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (results.length > 1)
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () {
                            final next = [...results]..removeAt(i);
                            widget.onPatchDoc({'searchResults': next});
                          },
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Color(0xFFF87171),
                          ),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('${widget.panelUid}_sr_site_${results[i]['id']}'),
                          initialValue: results[i]['siteName'].toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                          decoration: _dec(s.tr('Site name', 'Nama situs')),
                          onChanged: (v) {
                            final next = [...results];
                            next[i] = {...next[i], 'siteName': v};
                            widget.onPatchDoc({'searchResults': next});
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('${widget.panelUid}_sr_time_${results[i]['id']}'),
                          initialValue: results[i]['time'].toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                          decoration: _dec(s.tr('Date / time', 'Waktu')),
                          onChanged: (v) {
                            final next = [...results];
                            next[i] = {...next[i], 'time': v};
                            widget.onPatchDoc({'searchResults': next});
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: ValueKey('${widget.panelUid}_sr_durl_${results[i]['id']}'),
                    initialValue: results[i]['displayUrl'].toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: _dec(s.tr('Display URL', 'Tampilan URL')),
                    onChanged: (v) {
                      final next = [...results];
                      next[i] = {...next[i], 'displayUrl': v};
                      widget.onPatchDoc({'searchResults': next});
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: ValueKey('${widget.panelUid}_sr_title_${results[i]['id']}'),
                    initialValue: results[i]['title'].toString(),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: _dec(s.tr('Title', 'Judul hasil')),
                    onChanged: (v) {
                      final next = [...results];
                      next[i] = {...next[i], 'title': v};
                      widget.onPatchDoc({'searchResults': next});
                    },
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: ValueKey('${widget.panelUid}_sr_snip_${results[i]['id']}'),
                    initialValue: results[i]['snippet'].toString(),
                    maxLines: 2,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: _dec(s.tr('Snippet', 'Cuplikan teks')),
                    onChanged: (v) {
                      final next = [...results];
                      next[i] = {...next[i], 'snippet': v};
                      widget.onPatchDoc({'searchResults': next});
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
