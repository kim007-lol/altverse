import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';

class ReportDialog {
  static void show(BuildContext context, {required String targetType, required int targetId}) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return _ReportDialogContent(targetType: targetType, targetId: targetId);
      },
    );
  }

  static Widget _buildRadioMenu(String title, String value, String? groupValue, ValueChanged<String?> onChanged) {
    return RadioListTile<String>(
      title: Text(title, style: const TextStyle(fontSize: 14)),
      value: value,
      // ignore: deprecated_member_use
      groupValue: groupValue,
      // ignore: deprecated_member_use
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
    );
  }
}

class _ReportDialogContent extends StatefulWidget {
  final String targetType;
  final int targetId;

  const _ReportDialogContent({required this.targetType, required this.targetId});

  @override
  State<_ReportDialogContent> createState() => _ReportDialogContentState();
}

class _ReportDialogContentState extends State<_ReportDialogContent> {
  String? selectedReason;
  final reasonCtrl = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitReport() async {
    if (selectedReason == null || _isSubmitting) return;

    if (selectedReason == 'other' && reasonCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tambahkan rincian laporan.'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final body = {
        'target_type': widget.targetType, // e.g. 'user', 'episode', 'series', 'comment'
        'target_id': widget.targetId,
        'reason': selectedReason,
      };

      if (selectedReason == 'other') {
        body['description'] = reasonCtrl.text.trim();
      }

      final res = await ApiService.post('reports', body: body);

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      if (res.success || res.statusCode == 409) {
        Navigator.of(context).pop();
        messenger.showSnackBar(SnackBar(
          content: Text(res.success
              ? 'Laporan diterima. Terima kasih.'
              : 'Laporan kamu sedang ditinjau.'),
        ));
      } else {
        messenger.showSnackBar(const SnackBar(
          content: Text('Laporan belum terkirim. Coba lagi atau periksa apakah konten masih tersedia.'),
        ));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Periksa koneksi lalu coba lagi.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('Laporkan konten', style: TextStyle(fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pilih alasan laporan.'),
            const SizedBox(height: 16),
            ReportDialog._buildRadioMenu('Konten tidak pantas', 'inappropriate', selectedReason, (val) => setState(() => selectedReason = val)),
            ReportDialog._buildRadioMenu('Spam atau penipuan', 'spam', selectedReason, (val) => setState(() => selectedReason = val)),
            ReportDialog._buildRadioMenu('Pelecehan', 'harassment', selectedReason, (val) => setState(() => selectedReason = val)),
            ReportDialog._buildRadioMenu('Pelanggaran hak cipta', 'copyright', selectedReason, (val) => setState(() => selectedReason = val)),
            ReportDialog._buildRadioMenu('Lainnya', 'other', selectedReason, (val) => setState(() => selectedReason = val)),

            if (selectedReason == 'other') ...[
              const SizedBox(height: 16),
              TextField(
                controller: reasonCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Tambahkan rincian laporan',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Batal', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: (selectedReason != null && !_isSubmitting) ? _submitReport : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.red,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: _isSubmitting 
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Kirim laporan'),
        ),
      ],
    );
  }
}
