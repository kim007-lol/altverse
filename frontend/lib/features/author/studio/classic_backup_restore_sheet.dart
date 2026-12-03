import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import 'classic_fase3_ecosystem_logic.dart';

class ClassicBackupRestoreResult {
  const ClassicBackupRestoreResult({
    required this.mode,
    required this.restoredPanelsCount,
    required this.restoredCharactersCount,
    required this.panels,
    required this.characters,
  });

  final String mode;
  final int restoredPanelsCount;
  final int restoredCharactersCount;
  final List<Map<String, dynamic>> panels;
  final List<Map<String, dynamic>> characters;
}

class ClassicBackupRestoreSheet extends StatefulWidget {
  const ClassicBackupRestoreSheet({
    super.key,
    required this.episodeId,
    required this.episodeTitle,
    this.initialRawJson = '',
    this.exportBackup,
    this.restoreBackup,
    this.shareFile,
    this.pickJsonText,
  });

  final int episodeId;
  final String episodeTitle;
  final String initialRawJson;

  /// Optional test overrides. When null, live [ApiService] / platform APIs are used.
  final Future<ApiResponse> Function(int episodeId)? exportBackup;
  final Future<ApiResponse> Function(
    int episodeId,
    String mode,
    Map<String, dynamic> backup,
  )? restoreBackup;
  final Future<void> Function(String filename, String prettyJson)? shareFile;
  final Future<String?> Function()? pickJsonText;

  static Future<ClassicBackupRestoreResult?> show(
    BuildContext context, {
    required int episodeId,
    required String episodeTitle,
  }) {
    return showModalBottomSheet<ClassicBackupRestoreResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF141720),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ClassicBackupRestoreSheet(
        episodeId: episodeId,
        episodeTitle: episodeTitle,
      ),
    );
  }

  /// Quick helper to download/share a JSON backup directly (e.g. from Episode Management).
  static Future<String?> quickExportAndShare(
    BuildContext context, {
    required int episodeId,
  }) async {
    final s = AppStrings.current;
    final res = await ApiService.exportClassicEpisodeBackup(episodeId);
    if (!res.success || res.payload is! Map) {
      return res.message.isNotEmpty
          ? res.message
          : s.tr('Failed to export backup.', 'Gagal membuat cadangan JSON.');
    }
    final payload = (res.payload as Map).cast<String, dynamic>();
    final rawFilename = (payload['filename'] ?? 'episode-$episodeId.altverse.json')
        .toString()
        .trim();
    final filename = rawFilename.endsWith('.json')
        ? rawFilename
        : '$rawFilename.altverse.json';
    final backupObj = payload['backup'] is Map
        ? payload['backup']
        : payload;
    final pretty = const JsonEncoder.withIndent('  ').convert(backupObj);
    try {
      final dir = await getTemporaryDirectory();
      final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '-');
      final file = File('${dir.path}/$safeName');
      await file.writeAsString(pretty, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: safeName,
        ),
      );
      return null;
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: pretty));
      return s.tr(
        'Backup JSON copied to clipboard.',
        'JSON cadangan disalin ke clipboard.',
      );
    }
  }

  @override
  State<ClassicBackupRestoreSheet> createState() =>
      _ClassicBackupRestoreSheetState();
}

class _ClassicBackupRestoreSheetState extends State<ClassicBackupRestoreSheet> {
  final TextEditingController _jsonCtrl = TextEditingController();
  bool _exporting = false;
  bool _restoring = false;
  String? _exportFeedback;
  String? _lastExportedJson;
  String? _restoreError;

  ClassicBackupValidationResult? _validation;
  String _restoreMode = 'append'; // 'append' (safe default) | 'replace'
  bool _replaceConfirmed = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialRawJson.isNotEmpty) {
      _jsonCtrl.text = widget.initialRawJson;
      _validation = validateAndParseClassicBackupJson(widget.initialRawJson);
    }
  }

  @override
  void dispose() {
    _jsonCtrl.dispose();
    super.dispose();
  }

  void _onJsonChanged(String raw) {
    setState(() {
      _restoreError = null;
      _validation = raw.trim().isEmpty
          ? null
          : validateAndParseClassicBackupJson(raw);
    });
  }

  Future<void> _runExport() async {
    if (_exporting) return;
    final s = AppStrings.current;
    setState(() {
      _exporting = true;
      _exportFeedback = null;
    });
    try {
      final res = widget.exportBackup != null
          ? await widget.exportBackup!(widget.episodeId)
          : await ApiService.exportClassicEpisodeBackup(widget.episodeId);
      if (!mounted) return;
      if (!res.success || res.payload is! Map) {
        setState(() {
          _exporting = false;
          _exportFeedback = res.message.isNotEmpty
              ? res.message
              : s.tr(
                  'Failed to export backup JSON.',
                  'Gagal membuat file cadangan JSON.',
                );
        });
        return;
      }
      final payload = (res.payload as Map).cast<String, dynamic>();
      final rawName =
          (payload['filename'] ?? 'episode-${widget.episodeId}.altverse.json')
              .toString()
              .trim();
      final filename = rawName.endsWith('.json')
          ? rawName
          : '$rawName.altverse.json';
      final backupObj = payload['backup'] is Map ? payload['backup'] : payload;
      final pretty = const JsonEncoder.withIndent('  ').convert(backupObj);
      _lastExportedJson = pretty;

      if (widget.shareFile != null) {
        await widget.shareFile!(filename, pretty);
      } else {
        try {
          final dir = await getTemporaryDirectory();
          final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '-');
          final file = File('${dir.path}/$safeName');
          await file.writeAsString(pretty, flush: true);
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(file.path, mimeType: 'application/json')],
              subject: safeName,
            ),
          );
        } catch (_) {
          await Clipboard.setData(ClipboardData(text: pretty));
        }
      }
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _exportFeedback = s.tr(
          'Backup ready ($filename). You can also copy the JSON below.',
          'Cadangan siap ($filename). Kamu juga bisa menyalin JSON-nya.',
        );
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _exporting = false;
          _exportFeedback = s.tr(
            'Export failed. Check your connection and try again.',
            'Ekspor gagal. Periksa koneksi lalu coba lagi.',
          );
        });
      }
    }
  }

  Future<void> _pickFile() async {
    final s = AppStrings.current;
    try {
      if (widget.pickJsonText != null) {
        final content = await widget.pickJsonText!();
        if (content != null && mounted) {
          _jsonCtrl.text = content;
          _onJsonChanged(content);
        }
        return;
      }
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty || !mounted) return;
      final f = picked.files.first;
      String? text;
      if (f.bytes != null) {
        if (f.bytes!.length > kClassicBackupMaxBytes) {
          setState(() {
            _validation = const ClassicBackupValidationResult(
              isValid: false,
              errorEn: 'Backup file exceeds the 5 MB safety limit.',
              errorId: 'Ukuran file cadangan melebihi batas aman 5 MB.',
            );
          });
          return;
        }
        text = utf8.decode(f.bytes!, allowMalformed: false);
      } else if (f.path != null) {
        final file = File(f.path!);
        final size = await file.length();
        if (size > kClassicBackupMaxBytes) {
          if (mounted) {
            setState(() {
              _validation = const ClassicBackupValidationResult(
                isValid: false,
                errorEn: 'Backup file exceeds the 5 MB safety limit.',
                errorId: 'Ukuran file cadangan melebihi batas aman 5 MB.',
              );
            });
          }
          return;
        }
        text = await file.readAsString();
      }
      if (text != null && mounted) {
        _jsonCtrl.text = text;
        _onJsonChanged(text);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _restoreError = s.tr(
            'Unable to read the selected file. Try pasting JSON directly.',
            'File tidak dapat dibaca. Coba tempel teks JSON langsung.',
          );
        });
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = data?.text ?? '';
    if (!mounted) return;
    _jsonCtrl.text = raw;
    _onJsonChanged(raw);
  }

  Future<void> _runRestore() async {
    final preview = _validation?.preview;
    if (preview == null || _restoring) return;
    if (_restoreMode == 'replace' && !_replaceConfirmed) return;

    final s = AppStrings.current;
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    try {
      final res = widget.restoreBackup != null
          ? await widget.restoreBackup!(
              widget.episodeId,
              _restoreMode,
              preview.backupPayload,
            )
          : await ApiService.restoreClassicEpisodeBackup(
              widget.episodeId,
              mode: _restoreMode,
              backup: preview.backupPayload,
            );
      if (!mounted) return;
      if (!res.success || res.payload is! Map) {
        setState(() {
          _restoring = false;
          _restoreError = res.message.isNotEmpty
              ? res.message
              : s.tr(
                  'Restore failed. Your existing draft was not changed.',
                  'Pemulihan gagal. Draf kamu saat ini tetap aman.',
                );
        });
        return;
      }
      final payload = (res.payload as Map).cast<String, dynamic>();
      final panels = ((payload['panels'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final chars = ((payload['characters'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final panelsCount =
          (payload['restored_panels_count'] as num?)?.toInt() ?? panels.length;
      final charsCount =
          (payload['restored_characters_count'] as num?)?.toInt() ??
          chars.length;
      final mode = (payload['mode'] ?? _restoreMode).toString();
      Navigator.of(context).pop(
        ClassicBackupRestoreResult(
          mode: mode,
          restoredPanelsCount: panelsCount,
          restoredCharactersCount: charsCount,
          panels: panels,
          characters: chars,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _restoring = false;
          _restoreError = s.tr(
            'Restore failed due to a connection error. Your draft is unchanged.',
            'Pemulihan gagal karena gangguan koneksi. Draf tetap aman.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final preview = _validation?.preview;
    final validationError = _validation != null && !_validation!.isValid
        ? s.tr(
            _validation!.errorEn ?? 'Invalid backup JSON.',
            _validation!.errorId ?? 'JSON cadangan tidak valid.',
          )
        : null;
    final canRestore =
        preview != null &&
        !_restoring &&
        (_restoreMode == 'append' || _replaceConfirmed);

    return Container(
      color: const Color(0xFF141720),
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.backup_rounded,
                  color: Color(0xFFF59E0B),
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.tr('Backup & Restore JSON', 'Cadangkan / Pulihkan JSON'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: s.close,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
              ],
            ),
            Text(
              widget.episodeTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white60, fontSize: 12.5),
            ),
            const SizedBox(height: 14),

            // ─── Section 1: Export Backup ───
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1E2A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.download_rounded,
                        color: Color(0xFFF59E0B),
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          s.tr(
                            'Backup (.altverse.json)',
                            'Cadangkan (.altverse.json)',
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.tr(
                      'Export slides, characters, outline, and episode settings as a portable JSON file.',
                      'Simpan semua slide, tokoh, outline, dan pengaturan episode menjadi file JSON aman.',
                    ),
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const Key('classic_backup_export_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _exporting ? null : _runExport,
                        icon: _exporting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 18),
                        label: Text(
                          _exporting
                              ? s.tr('Exporting...', 'Menyiapkan cadangan...')
                              : s.tr(
                                  'Export .altverse.json',
                                  'Unduh / Bagikan .altverse.json',
                                ),
                        ),
                      ),
                      if (_lastExportedJson != null)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFFCD34D),
                            side: const BorderSide(color: Color(0x66F59E0B)),
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: _lastExportedJson!),
                            );
                            if (mounted) {
                              setState(() {
                                _exportFeedback = s.tr(
                                  'Backup JSON copied to clipboard.',
                                  'JSON cadangan disalin ke clipboard.',
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.content_copy_rounded, size: 16),
                          label: Text(s.tr('Copy JSON', 'Salin JSON')),
                        ),
                    ],
                  ),
                  if (_exportFeedback != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _exportFeedback!,
                      style: const TextStyle(
                        color: Color(0xFFFCD34D),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ─── Section 2: Restore Backup ───
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1E2A),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.restore_rounded,
                        color: Color(0xFFF59E0B),
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          s.tr(
                            'Restore from JSON (.altverse.json)',
                            'Pulihkan dari JSON (.altverse.json)',
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('classic_backup_pick_file_btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFCD34D),
                          side: const BorderSide(color: Color(0x66F59E0B)),
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _restoring ? null : _pickFile,
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: Text(
                          s.tr('Pick .json File', 'Pilih File .json'),
                        ),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.2),
                          ),
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _restoring ? null : _pasteFromClipboard,
                        icon: const Icon(Icons.content_paste_rounded, size: 17),
                        label: Text(
                          s.tr('Paste Clipboard', 'Tempel Clipboard'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('classic_backup_json_input'),
                    controller: _jsonCtrl,
                    maxLines: 4,
                    onChanged: _onJsonChanged,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                    decoration: InputDecoration(
                      labelText: s.tr(
                        'Or paste .altverse.json content here',
                        'Atau tempel isi .altverse.json di sini',
                      ),
                      labelStyle: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                      filled: true,
                      fillColor: Colors.black26,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (validationError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const Key('classic_backup_error_banner'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0x26EF4444),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0x88EF4444)),
                      ),
                      child: Text(
                        validationError,
                        style: const TextStyle(
                          color: Color(0xFFFCA5A5),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  if (preview != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      key: const Key('classic_backup_preview_card'),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0x1AF59E0B),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0x66F59E0B)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr('Backup Verified (v1)', 'Cadangan Tervalidasi (v1)'),
                            style: const TextStyle(
                              color: Color(0xFFFCD34D),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${preview.seriesTitle.isNotEmpty ? preview.seriesTitle : 'Series'} · Ep.${preview.episodeNumber} ${preview.episodeTitle}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.tr(
                              '${preview.panelCount} slides · ${preview.characterCount} characters · Ratio ${preview.aspectRatio}',
                              '${preview.panelCount} slide · ${preview.characterCount} tokoh · Rasio ${preview.aspectRatio}',
                            ),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.tr('Restore Mode', 'Mode Pemulihan'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildModeOption(
                      key: const Key('restore_mode_append'),
                      value: 'append',
                      title: s.tr(
                        'Append to End of Slides (Safe, Default)',
                        'Tambahkan ke Akhir Slide (Aman, Default)',
                      ),
                      subtitle: s.tr(
                        'Keeps all current draft slides and appends backup slides at the end.',
                        'Mempertahankan seluruh slide draf saat ini dan menambahkan slide cadangan di akhir.',
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildModeOption(
                      key: const Key('restore_mode_replace'),
                      value: 'replace',
                      title: s.tr(
                        'Replace All Draft Slides',
                        'Ganti Seluruh Slide Draf',
                      ),
                      subtitle: s.tr(
                        'Replaces current draft slides with the backup (Undo remains available in this session).',
                        'Mengganti seluruh slide draf saat ini dengan isi cadangan (Undo tetap tersedia di sesi ini).',
                      ),
                    ),
                    if (_restoreMode == 'replace') ...[
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0x22EF4444),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0x66EF4444)),
                        ),
                        child: CheckboxListTile(
                          key: const Key('restore_replace_confirm_checkbox'),
                          activeColor: const Color(0xFFD97706),
                          value: _replaceConfirmed,
                          onChanged: (v) =>
                              setState(() => _replaceConfirmed = v == true),
                          title: Text(
                            s.tr(
                              'I understand all current draft slides will be replaced by this backup.',
                              'Saya paham seluruh slide draf saat ini akan diganti oleh cadangan ini.',
                            ),
                            style: const TextStyle(
                              color: Color(0xFFFCA5A5),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                  if (_restoreError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _restoreError!,
                      style: const TextStyle(
                        color: Color(0xFFFCA5A5),
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const Key('classic_backup_restore_submit_btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                    ),
                    onPressed: canRestore ? _runRestore : null,
                    icon: _restoring
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.restore_rounded, size: 18),
                    label: Text(
                      _restoring
                          ? s.tr('Restoring...', 'Memulihkan...')
                          : s.tr('Restore Backup Now', 'Pulihkan Cadangan Sekarang'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeOption({
    required Key key,
    required String value,
    required String title,
    required String subtitle,
  }) {
    final selected = _restoreMode == value;
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() {
        _restoreMode = value;
        if (value == 'append') _replaceConfirmed = false;
      }),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? const Color(0x22F59E0B) : Colors.black26,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? const Color(0xFFF59E0B)
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? const Color(0xFFF59E0B) : Colors.white54,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
