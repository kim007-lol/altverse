import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<dynamic> _reports = [];
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _fetchReports();
  }

  Future<void> _fetchReports() async {
    setState(() { _isLoading = true; _hasError = false; });
    try {
      final res = await ApiService.get(ApiEndpoints.reports, forceRefresh: true);
      if (res.success && mounted) {
        setState(() => _reports = res.payload['data'] ?? []);
      } else if (mounted) {
        setState(() => _hasError = true);
      }
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _deleteReport(int id) async {
    final s = context.strings;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr('Withdraw Report?', 'Tarik Report?')),
        content: Text(s.tr('This report will be withdrawn and canceled.', 'Report ini akan ditarik dan dibatalkan.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text(s.tr('Withdraw Report', 'Tarik Report')),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final res = await ApiService.delete(ApiEndpoints.reportDetail(id));
      if (res.success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.tr('Report withdrawn successfully', 'Report berhasil ditarik'))),
        );
        _fetchReports();
      }
    } catch (_) {}
  }

  String _formatTime(String? dateStr, AppStrings s) {
    if (dateStr == null) return '';
    try {
      return s.formatTimeAgo(DateTime.parse(dateStr));
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.reportsTitle),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _hasError
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(s.tr('Failed to load reports', 'Gagal memuat laporan')),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _fetchReports, child: Text(s.retry)),
                ]))
          : _reports.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.flag_outlined, size: 64, color: Colors.grey[300]),
                      const SizedBox(height: 16),
                      Text(s.reportsEmptyTitle, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey[600])),
                      const SizedBox(height: 8),
                      Text(s.reportsEmptySubtitle, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Colors.grey[400])),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _fetchReports,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: _reports.length,
                    itemBuilder: (ctx, i) {
                      final report = _reports[i];
                      final status = report['status'] ?? 'pending';
                      final rawType =
                          report['target_type'] ?? report['reportable_type'] ?? s.tr('Content', 'Konten');
                      final type = rawType.toString().split('\\').last;
                      final targetId = report['target_id'];
                      final desc =
                          (report['description'] ?? report['details'] ?? '')
                              .toString()
                              .trim();

                      Color statusColor;
                      String statusText;
                      switch (status) {
                        case 'resolved':
                          statusColor = Colors.green;
                          statusText = s.tr('Resolved', 'Selesai');
                          break;
                        case 'dismissed':
                        case 'rejected':
                          statusColor = Colors.red;
                          statusText = s.tr('Dismissed', 'Ditolak');
                          break;
                        default:
                          statusColor = Colors.orange;
                          statusText = s.tr('Pending Review', 'Menunggu Review');
                      }

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.withAlpha(40)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: statusColor.withAlpha(20),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    statusText,
                                    style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                                if (status == 'pending')
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                                    onPressed: () => _deleteReport(report['id']),
                                    tooltip: s.tr('Withdraw Report', 'Tarik Report'),
                                    constraints: const BoxConstraints(),
                                    padding: EdgeInsets.zero,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              s.tr(
                                'Reason: ${report['reason'] ?? 'No reason provided'}',
                                'Alasan: ${report['reason'] ?? 'Tidak ada alasan'}',
                              ),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            if (desc.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                desc,
                                style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Icon(Icons.flag_rounded, size: 14, color: Colors.grey[400]),
                                const SizedBox(width: 4),
                                Text(
                                  targetId != null
                                      ? s.tr('Reported content: $type #$targetId', 'Dilaporkan pada konten: $type #$targetId')
                                      : s.tr('Reported content: $type', 'Dilaporkan pada konten: $type'),
                                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(Icons.access_time_rounded, size: 14, color: Colors.grey[400]),
                                const SizedBox(width: 4),
                                Text(
                                  _formatTime(report['created_at'], s),
                                  style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
