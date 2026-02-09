import '../../shared/widgets/guest_auth_prompt.dart';
import '../../shared/widgets/report_dialog.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../author/studio/classic_fase5_reader_logic.dart';

/// Stateful sheet for viewing, creating, and deleting per-panel comments
/// while safely managing its own TextEditingController lifecycle.
class ClassicPanelCommentsSheet extends StatefulWidget {
  final String panelUid;
  final int slideNumber;
  final int? currentUserId;
  final AppThemeTokens tokens;

  const ClassicPanelCommentsSheet({
    super.key,
    required this.panelUid,
    required this.slideNumber,
    required this.currentUserId,
    required this.tokens,
  });

  @override
  State<ClassicPanelCommentsSheet> createState() =>
      _ClassicPanelCommentsSheetState();
}

class _ClassicPanelCommentsSheetState extends State<ClassicPanelCommentsSheet> {
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await ApiService.get(
      ApiEndpoints.readerPanelComments(widget.panelUid),
    );
    if (!mounted) return;
    if (res.success && res.payload is Map) {
      final raw = res.payload['comments'];
      setState(() {
        _comments = raw is List
            ? raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList()
            : [];
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (!requireAuthForAction(
      context,
      actionEn: 'comment on slides',
      actionId: 'berkomentar di slide',
    )) {
      return;
    }
    final cleaned = sanitizePanelCommentInput(_controller.text);
    if (cleaned.isEmpty || _sending) return;
    setState(() => _sending = true);
    final res = await ApiService.post(
      ApiEndpoints.readerPanelComments(widget.panelUid).split('?').first,
      body: {'body': cleaned},
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (res.success && res.payload is Map && res.payload['comment'] is Map) {
      _controller.clear();
      setState(() {
        _comments = [
          Map<String, dynamic>.from(res.payload['comment'] as Map),
          ..._comments,
        ];
      });
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message.isNotEmpty
                ? res.message
                : context.strings.tr(
                    'Failed to post slide comment.',
                    'Gagal mengirim komentar slide.',
                  ),
          ),
        ),
      );
    }
  }

  Future<void> _deleteComment(int commentId) async {
    final res = await ApiService.delete(
      ApiEndpoints.readerPanelCommentDelete(commentId),
    );
    if (!mounted) return;
    if (res.success) {
      setState(() {
        _comments.removeWhere((c) => c['id'] == commentId);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tokens;
    final s = context.strings;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.forum_outlined, size: 18, color: t.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr(
                          'Slide #${widget.slideNumber} Comments',
                          'Komentar Slide #${widget.slideNumber}',
                        ),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: t.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.maybePop(context),
                      icon: Icon(Icons.close_rounded, color: t.textSecondary),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: t.border),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _comments.isEmpty
                        ? Center(
                            child: Text(
                              s.tr(
                                'No comments on this slide yet.',
                                'Belum ada komentar pada slide ini.',
                              ),
                              style: TextStyle(color: t.textSecondary),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: _comments.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, idx) {
                              final c = _comments[idx];
                              final author = c['author'] is Map
                                  ? c['author'] as Map
                                  : const {};
                              final authorName = (author['pen_name'] ??
                                      author['name'] ??
                                      author['username'] ??
                                      s.tr('Reader', 'Pembaca'))
                                  .toString();
                              final commentId = int.tryParse('${c['id']}');
                              final isOwn = widget.currentUserId != null &&
                                  author['id'] == widget.currentUserId;
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: t.surfaceAlt,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: t.border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            authorName,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12.5,
                                              color: t.textPrimary,
                                            ),
                                          ),
                                        ),
                                        if (isOwn)
                                          IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () =>
                                                _deleteComment(c['id'] as int),
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 16,
                                              color: Colors.redAccent,
                                            ),
                                          ),
                                        if (!isOwn && widget.currentUserId != null && commentId != null)
                                          IconButton(
                                            tooltip: s.tr(
                                              'Report comment',
                                              'Laporkan komentar',
                                            ),
                                            icon: const Icon(Icons.flag_outlined, size: 16),
                                            onPressed: () => ReportDialog.show(context, targetType: 'panel_comment', targetId: commentId),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      (c['body'] ?? '').toString(),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: t.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                decoration: BoxDecoration(
                  color: t.surface,
                  border: Border(top: BorderSide(color: t.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        enabled: widget.currentUserId != null && !_sending,
                        maxLength: 1000,
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: widget.currentUserId != null
                              ? s.tr(
                                  'Write a slide comment...',
                                  'Tulis komentar slide...',
                                )
                              : s.tr(
                                  'Sign in to comment...',
                                  'Masuk untuk berkomentar...',
                                ),
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed:
                          (widget.currentUserId != null && !_sending)
                              ? _submit
                              : null,
                      icon: const Icon(Icons.send_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

