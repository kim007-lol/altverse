import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_rules.dart';
import '../../../core/utils/qris_helper.dart';
import '../../../core/utils/user_message.dart';
import '../../../core/widgets/pop_panel.dart';

/// Paywall Gate terpusat untuk mengunci seluruh fitur eksklusif Author Pro
/// bagi pengguna Free Author.
class AuthorProPaywall {
  static Future<void> showGate(
    BuildContext context, {
    required String featureTitle,
    required String description,
  }) async {
    final tokens = AppTheme.tokensOf(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.cardRadius + 8),
        ),
        side: BorderSide(color: tokens.border, width: tokens.borderWidth),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: tokens.border,
                        width: tokens.borderWidth,
                      ),
                    ),
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      color: tokens.accent,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PopTag(
                          label: 'PAYWALL GATE • AUTHOR PRO',
                          icon: Icons.lock_rounded,
                          isAccent: true,
                          fontSize: 9,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          featureTitle,
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                description,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              PopPanel(
                padding: const EdgeInsets.all(14),
                borderRadius: tokens.cardRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: tokens.surfaceSecondary,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'KEUNTUNGAN UPGRADE AUTHOR PRO:',
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _gateBullet(
                      'Potongan penarikan 0% (Akun Free dipotong 20%)',
                      tokens,
                    ),
                    _gateBullet(
                      'Unlimited Checkpoint, Adegan & Episode AU Modern',
                      tokens,
                    ),
                    _gateBullet(
                      'Audio Voice Call telepon kustom & Jadwal Rilis Otomatis',
                      tokens,
                    ),
                    _gateBullet(
                      'Analitik 30/90 hari, Ekspor CSV & Lencana Emas Author Pro',
                      tokens,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: PopButton(
                      label: 'Nanti Saja',
                      isPrimary: false,
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: PopButton(
                      label: 'Lihat Paket Author Pro',
                      icon: Icons.workspace_premium_rounded,
                      isPrimary: true,
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AuthorProScreen(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _gateBullet(String text, AppThemeTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle_rounded, size: 15, color: tokens.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Layar Langganan Author Pro (Paket Tunai Rupiah & Konfirmasi QRIS Manual Admin).
class AuthorProScreen extends StatefulWidget {
  const AuthorProScreen({super.key});

  @override
  State<AuthorProScreen> createState() => _AuthorProScreenState();
}

class _AuthorProScreenState extends State<AuthorProScreen> {
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isUploadingProof = false;
  bool _isPro = MoneyRules.current.isAuthorPro;
  bool _isLifetime = false;
  int _daysLeft = MoneyRules.current.authorProDaysLeft;
  String _expiryLabel = MoneyRules.current.formattedProExpiry;
  int _uniqueCode = 142;

  String _selectedPackageId = 'pro_3m';
  final _paymentNoteCtrl = TextEditingController();
  final _proofUrlCtrl = TextEditingController();
  File? _localProofFile;
  String? _uploadedProofUrl;
  Map<String, dynamic>? _submittedOrder;

  List<Map<String, dynamic>> _packages = [
    {
      'id': 'pro_1m',
      'name': 'Paket Bulanan (1 Bulan)',
      'duration_days': 30,
      'price_idr': 29000,
      'monthly_equivalent_idr': 29000,
      'badge': 'COBA PRO',
      'is_lifetime': false,
    },
    {
      'id': 'pro_3m',
      'name': 'Paket Musiman (3 Bulan)',
      'duration_days': 90,
      'price_idr': 75000,
      'monthly_equivalent_idr': 25000,
      'badge': 'HEMAT 15% • PALING LARIS',
      'is_lifetime': false,
    },
    {
      'id': 'pro_12m',
      'name': 'Paket Tahunan (12 Bulan)',
      'duration_days': 365,
      'price_idr': 249000,
      'monthly_equivalent_idr': 20750,
      'badge': 'HEMAT 30% • PRO CREATOR',
      'is_lifetime': false,
    },
    {
      'id': 'pro_lifetime',
      'name': 'Paket Lifetime (Selamanya)',
      'duration_days': 36500,
      'price_idr': 499000,
      'monthly_equivalent_idr': 0,
      'badge': 'SEKALI BAYAR SELAMANYA',
      'is_lifetime': true,
    },
  ];

  @override
  void initState() {
    super.initState();
    _fetchStatus();
  }

  @override
  void dispose() {
    _paymentNoteCtrl.dispose();
    _proofUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchStatus() async {
    await MoneyRules.refresh();
    try {
      final res = await ApiService.get(ApiEndpoints.authorProStatus);
      if (res.success && res.payload is Map) {
        final data = res.payload as Map;
        final rawPackages = data['packages'];
        if (rawPackages is List && rawPackages.isNotEmpty) {
          _packages = rawPackages
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          if (!_packages.any((p) => p['id'] == _selectedPackageId) &&
              _packages.isNotEmpty) {
            _selectedPackageId = (_packages.first['id'] ?? 'pro_3m').toString();
          }
        }
        _isPro = data['is_author_pro'] == true;
        _isLifetime = data['is_lifetime'] == true;
        _daysLeft = (data['days_left'] as num?)?.toInt() ??
            MoneyRules.current.authorProDaysLeft;
        if (_daysLeft >= 3650) {
          _isLifetime = true;
        }
        _uniqueCode = (data['unique_code'] as num?)?.toInt() ?? 142;
        final rawUntil = data['author_pro_until']?.toString();
        if (rawUntil != null && rawUntil.isNotEmpty) {
          final dt = DateTime.tryParse(rawUntil);
          if (dt != null) {
            final d = dt.toLocal();
            const months = [
              'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
              'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
            ];
            _expiryLabel = '${d.day} ${months[d.month - 1]} ${d.year}';
          }
        }
        if (data['pending_order'] is Map && _submittedOrder == null) {
          final pending = Map<String, dynamic>.from(data['pending_order'] as Map);
          _submittedOrder = {
            'reference_code': pending['order_id'],
            'total_transfer_idr': pending['amount_idr'],
            'proof_url': pending['proof_url'],
          };
          final pUrl = pending['proof_url']?.toString() ?? '';
          if (pUrl.isNotEmpty) {
            _uploadedProofUrl = pUrl;
          }
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Map<String, dynamic> get _selectedPackage {
    return _packages.firstWhere(
      (p) => p['id'] == _selectedPackageId,
      orElse: () => _packages.first,
    );
  }

  String _formatIdr(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
        );
  }

  Future<void> _pickProofImage({String? uploadToOrderId}) async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      final file = File(picked.path);
      setState(() {
        _localProofFile = file;
      });
      if (uploadToOrderId != null && uploadToOrderId.isNotEmpty) {
        await _uploadProofFile(uploadToOrderId, file);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal memilih foto bukti transfer.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<String?> _uploadProofFile(String orderId, File file) async {
    setState(() => _isUploadingProof = true);
    try {
      final res = await ApiService.multipart(
        ApiEndpoints.topupProof(orderId),
        files: {'file': file},
      );
      if (!mounted) return null;
      if (res.success && res.payload is Map) {
        final data = res.payload as Map;
        final url = (data['proof_url'] ?? '').toString();
        setState(() {
          _uploadedProofUrl = url.isNotEmpty ? url : 'uploaded';
          _isUploadingProof = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Foto bukti transfer berhasil diunggah ke Admin!',
            ),
            backgroundColor: Colors.green,
          ),
        );
        return url;
      } else {
        setState(() => _isUploadingProof = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isUploadingProof = false);
    }
    return null;
  }

  Future<void> _submitSubscription({bool openWhatsApp = true}) async {
    final rawNote = _paymentNoteCtrl.text.trim();
    final note = rawNote.isEmpty
        ? 'Konfirmasi via WhatsApp ${QrisHelper.adminWhatsAppDisplay}'
        : rawNote;

    final pkg = _selectedPackage;
    final pkgName = (pkg['name'] ?? 'Author Pro').toString();
    final basePrice = (pkg['price_idr'] as num?)?.toInt() ?? 75000;

    setState(() => _isSubmitting = true);
    try {
      final res = await ApiService.post(
        ApiEndpoints.authorProSubscribe,
        body: {
          'package_id': _selectedPackageId,
          'payment_note': note,
          'proof_url': _uploadedProofUrl ?? _proofUrlCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      if (res.success && res.payload is Map) {
        final orderData = Map<String, dynamic>.from(res.payload as Map);
        final refCode = (orderData['reference_code'] ?? 'PRO-ORDER').toString();
        String? finalProofUrl = _uploadedProofUrl;
        if (_localProofFile != null && refCode.isNotEmpty) {
          final uploaded = await _uploadProofFile(refCode, _localProofFile!);
          if (!mounted) return;
          if (uploaded != null && uploaded.isNotEmpty) {
            finalProofUrl = uploaded;
            orderData['proof_url'] = uploaded;
          }
        }
        setState(() {
          _submittedOrder = orderData;
        });
        if (openWhatsApp) {
          final extraProof = (finalProofUrl != null &&
                  finalProofUrl.startsWith('http'))
              ? '\n- Foto Bukti TF: $finalProofUrl'
              : '';
          final waMsg =
              'Halo Admin Altverse, saya ingin konfirmasi pembayaran QRIS (himstore) untuk langganan *Author Pro*:\n'
              '- Kode Referensi: *$refCode*\n'
              '- Paket: *$pkgName*\n'
              '- Nominal QRIS: *Rp ${_formatIdr(basePrice)}*\n'
              '- Catatan Pengirim: $note$extraProof\n\n'
              'Mohon bantuannya untuk verifikasi dan aktivasi akun Author Pro saya. Terima kasih!';
          await QrisHelper.openWhatsAppConfirmation(
            context,
            message: waMsg,
          );
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Pengajuan Author Pro tercatat di sistem Admin!',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(userMessage(res)),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        final fallbackMsg =
            'Halo Admin Altverse, saya ingin konfirmasi pembayaran QRIS (himstore) untuk langganan *Author Pro*:\n'
            '- Paket: *$pkgName*\n'
            '- Nominal QRIS: *Rp ${_formatIdr(basePrice)}*\n'
            '- Catatan Pengirim: $note';
        if (openWhatsApp) {
          await QrisHelper.openWhatsAppConfirmation(
            context,
            message: fallbackMsg,
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Gagal mengirim konfirmasi. Periksa koneksi Anda.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final pkg = _selectedPackage;
    final basePrice = (pkg['price_idr'] as num?)?.toInt() ?? 75000;
    final totalTransfer = basePrice + _uniqueCode;

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        backgroundColor: tokens.background,
        elevation: 0,
        title: Text(
          'Langganan Author Pro',
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: tokens.textPrimary,
          ),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: tokens.accent))
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 36),
              children: [
                // ─── 1. Status / Hero Card ───
                _buildStatusHeroCard(tokens),
                const SizedBox(height: 22),

                // ─── 2. Perbandingan Fitur Free vs Pro ───
                const PopSectionTitle(
                  title: 'Keuntungan Eksklusif Author Pro',
                  subtitle:
                      'Dirancang untuk kreator AU Klasik & AU Modern Interaktif',
                ),
                const SizedBox(height: 12),
                _buildComparisonCard(tokens),
                const SizedBox(height: 24),

                // ─── 3. Pilihan Paket Harga (Tunai Rupiah) ───
                const PopSectionTitle(
                  title: 'Pilih Paket Langganan (Tunai IDR)',
                  subtitle:
                      'Bukan koin pembaca. Pembayaran tunai via QRIS Admin.',
                ),
                const SizedBox(height: 12),
                ..._packages.map((p) => _buildPackageTile(p, tokens)),
                const SizedBox(height: 24),

                // ─── 4. Pembayaran QRIS Manual Admin ───
                const PopSectionTitle(
                  title: 'Pembayaran QRIS Manual Admin',
                  subtitle:
                      'Transfer sesuai nominal kode unik agar verifikasi cepat',
                ),
                const SizedBox(height: 12),
                _buildQrisPaymentCard(
                  tokens: tokens,
                  pkg: pkg,
                  basePrice: basePrice,
                  totalTransfer: totalTransfer,
                ),
              ],
            ),
    );
  }

  Widget _buildStatusHeroCard(AppThemeTokens tokens) {
    if (_isPro) {
      final isLifetimeActive = _isLifetime || _daysLeft >= 3650;
      final progress = isLifetimeActive ? 1.0 : (_daysLeft / 30).clamp(0.08, 1.0);
      return PopPanel(
        padding: const EdgeInsets.all(18),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(4, 4),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                PopTag(
                  label: isLifetimeActive
                      ? 'STATUS: AUTHOR PRO LIFETIME'
                      : 'STATUS: AUTHOR PRO AKTIF',
                  icon: Icons.workspace_premium_rounded,
                  isAccent: true,
                  fontSize: 9.5,
                ),
                PopTag(
                  label: isLifetimeActive
                      ? 'AKTIF SELAMANYA'
                      : 'SISA $_daysLeft HARI',
                  backgroundColor: Colors.green.withValues(alpha: 0.18),
                  textColor: Colors.green.shade800,
                  fontSize: 9.5,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              isLifetimeActive
                  ? 'Masa Aktif: LIFETIME (Selamanya)'
                  : 'Masa Aktif s/d $_expiryLabel',
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Seluruh fitur eksklusif Author Pro terbuka penuh: potongan penarikan 0%, kuota AU Modern tanpa batas, audio voice call, dan analitik penuh.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: tokens.surfaceSecondary,
                valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
              ),
            ),
          ],
        ),
      );
    }

    return PopPanel(
      padding: const EdgeInsets.all(18),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(4, 4),
      backgroundColor: tokens.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              PopTag(
                label: 'STATUS: AUTHOR REGULER (FREE)',
                icon: Icons.info_outline_rounded,
                isAccent: false,
                fontSize: 9.5,
              ),
              PopTag(
                label: 'MULAI RP 29.000/BLN',
                isAccent: true,
                fontSize: 9.5,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Simpan 100% Penghasilanmu & Buka Studio AU Tanpa Batas',
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.border, width: 1.2),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_rounded, color: tokens.accent, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ilustrasi Hemat: Jika kamu menarik Rp 200.000, akun Free dipotong Rp 40.000 (20%). Dengan Author Pro Rp 29.000/bln, potongan jadi Rp 0 (langsung hemat Rp 11.000 + dapat semua fitur Pro).',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonCard(AppThemeTokens tokens) {
    const rows = [
      (
        title: 'Potongan Penarikan Dana (Fee)',
        free: 'Dipotong 20%',
        pro: '0% (Bebas Potongan)',
      ),
      (
        title: 'Kuota Studio AU Modern',
        free: 'Maks 3 CP, 15 Adegan, 3 Ep',
        pro: 'Tanpa Batas (Unlimited)',
      ),
      (
        title: 'Audio Voice Call Simulasi HP',
        free: 'Hanya teks transkrip',
        pro: 'Upload Audio Suara Kustom',
      ),
      (
        title: 'Penjadwalan Rilis Episode',
        free: 'Publish manual',
        pro: 'Jadwal Rilis Otomatis',
      ),
      (
        title: 'Analitik 30/90 Hari & Ekspor CSV',
        free: 'Hanya 7 hari terakhir',
        pro: 'Terbuka Penuh + Unduh CSV',
      ),
      (
        title: 'Identitas & Prioritas Discover',
        free: 'Standar',
        pro: 'Badge Author Pro & Spotlight',
      ),
    ];

    return PopPanel(
      padding: const EdgeInsets.all(14),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(3, 3),
      backgroundColor: tokens.surface,
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.workspace_premium_rounded,
                  size: 18,
                  color: tokens.accent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rows[i].title,
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Free: ${rows[i].free}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'Pro: ${rows[i].pro}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: tokens.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPackageTile(Map<String, dynamic> pkg, AppThemeTokens tokens) {
    final id = (pkg['id'] ?? '').toString();
    final selected = id == _selectedPackageId;
    final price = (pkg['price_idr'] as num?)?.toInt() ?? 0;
    final monthly = (pkg['monthly_equivalent_idr'] as num?)?.toInt() ?? price;
    final days = (pkg['duration_days'] as num?)?.toInt() ?? 30;
    final isLifetimePkg = pkg['is_lifetime'] == true || days >= 3650;
    final badge = (pkg['badge'] ?? '').toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PopPanel(
        onTap: () => setState(() => _selectedPackageId = id),
        padding: const EdgeInsets.all(16),
        borderRadius: tokens.cardRadius,
        shadowOffset: selected ? const Offset(4, 4) : const Offset(2, 2),
        backgroundColor: selected
            ? tokens.accent.withValues(alpha: 0.1)
            : tokens.surface,
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? tokens.accent : tokens.textSecondary,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (badge.isNotEmpty) ...[
                    PopTag(
                      label: badge,
                      isAccent: selected || isLifetimePkg,
                      fontSize: 8.5,
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    (pkg['name'] ?? '').toString(),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isLifetimePkg
                        ? 'Aktif Selamanya (Lifetime) • Tanpa biaya bulanan lagi'
                        : 'Durasi $days hari • Setara Rp ${_formatIdr(monthly)} / bulan',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              'Rp ${_formatIdr(price)}',
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: tokens.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQrisPaymentCard({
    required AppThemeTokens tokens,
    required Map<String, dynamic> pkg,
    required int basePrice,
    required int totalTransfer,
  }) {
    final pkgName = (pkg['name'] ?? 'Author Pro').toString();
    final hasProof =
        _uploadedProofUrl != null && _uploadedProofUrl!.trim().isNotEmpty;

    if (_submittedOrder != null) {
      final ref = (_submittedOrder!['reference_code'] ?? '').toString();
      final total =
          (_submittedOrder!['total_transfer_idr'] as num?)?.toInt() ??
              basePrice;
      final extraProof =
          (hasProof && _uploadedProofUrl!.startsWith('http'))
              ? '\n- Foto Bukti TF: $_uploadedProofUrl'
              : '';
      final waMsg =
          'Halo Admin Altverse, saya ingin konfirmasi pembayaran QRIS (himstore) untuk langganan *Author Pro*:\n'
          '- Kode Referensi: *$ref*\n'
          '- Paket: *$pkgName*\n'
          '- Nominal QRIS: *Rp ${_formatIdr(total)}*\n'
          '- Catatan Pengirim: ${_paymentNoteCtrl.text.trim().isEmpty ? "-" : _paymentNoteCtrl.text.trim()}$extraProof\n\n'
          'Mohon bantuannya untuk verifikasi dan aktivasi akun Author Pro saya. Terima kasih!';

      return PopPanel(
        padding: const EdgeInsets.all(18),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PopTag(
              label: 'MENUNGGU VERIFIKASI ADMIN',
              icon: Icons.hourglass_top_rounded,
              isAccent: true,
              fontSize: 9.5,
            ),
            const SizedBox(height: 12),
            Text(
              'Pengajuan Author Pro Terkirim!',
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Kode Referensi: $ref\n'
              'Merchant QRIS: ${QrisHelper.merchantName} (NMID: ${QrisHelper.nmid})\n'
              'Nominal Pembayaran: Rp ${_formatIdr(total)}\n'
              'WhatsApp Konfirmasi: ${QrisHelper.adminWhatsAppDisplay}\n\n'
              'Unggah foto bukti pembayaran QRIS di bawah (atau kirim ke WhatsApp Admin) agar status Author Pro segera diaktifkan.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            if (_localProofFile != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  _localProofFile!,
                  height: 150,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              )
            else if (hasProof && _uploadedProofUrl!.startsWith('http'))
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  ApiService.getImageUrl(_uploadedProofUrl),
                  height: 150,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            if (_localProofFile != null || hasProof)
              const SizedBox(height: 10),
            PopButton(
              label: hasProof
                  ? 'Ganti Foto Bukti Transfer (Terkirim ke Admin)'
                  : 'Unggah Foto Bukti Transfer ke Admin',
              icon: Icons.upload_file_rounded,
              isPrimary: !hasProof,
              isLoading: _isUploadingProof,
              onPressed: _isUploadingProof
                  ? null
                  : () => _pickProofImage(uploadToOrderId: ref),
            ),
            const SizedBox(height: 8),
            PopButton(
              label:
                  'Buka Chat WhatsApp Admin (${QrisHelper.adminWhatsAppDisplay})',
              icon: Icons.chat_rounded,
              isPrimary: true,
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              onPressed: () {
                QrisHelper.openWhatsAppConfirmation(context, message: waMsg);
              },
            ),
            const SizedBox(height: 8),
            PopButton(
              label: 'Buat Pengajuan Lain',
              isPrimary: false,
              onPressed: () => setState(() => _submittedOrder = null),
            ),
          ],
        ),
      );
    }

    return PopPanel(
      padding: const EdgeInsets.all(18),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(4, 4),
      backgroundColor: tokens.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Kartu QRIS Dinamis himstore (harga otomatis sesuai paket yang dipilih)
          QrisDynamicCard(
            amountIdr: basePrice,
            itemLabel: pkgName,
          ),
          const SizedBox(height: 16),

          // Rincian Nominal Otomatis
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TOTAL BAYAR QRIS (${pkgName.toUpperCase()})',
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: tokens.textSecondary,
                      ),
                    ),
                    Text(
                      'Rp ${_formatIdr(basePrice)}',
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: tokens.accent,
                      ),
                    ),
                    Text(
                      'Nominal otomatis terisi saat QR di-scan • WA: ${QrisHelper.adminWhatsAppDisplay}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          TextField(
            controller: _paymentNoteCtrl,
            decoration: const InputDecoration(
              labelText: 'Nama Pengirim & Bank / e-Wallet (Opsional)',
              hintText: 'mis. Transfer dari GoPay a.n. Rizky Pratama',
              prefixIcon: Icon(Icons.receipt_long_rounded),
            ),
          ),
          const SizedBox(height: 12),

          // Lampirkan Foto Bukti Transfer
          PopPanel(
            padding: const EdgeInsets.all(12),
            borderRadius: tokens.cardRadius,
            shadowOffset: const Offset(2, 2),
            backgroundColor: _localProofFile != null
                ? Colors.green.withValues(alpha: 0.08)
                : tokens.surfaceSecondary,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _localProofFile != null
                          ? Icons.check_circle_rounded
                          : Icons.add_photo_alternate_rounded,
                      size: 18,
                      color: _localProofFile != null
                          ? Colors.green.shade700
                          : tokens.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _localProofFile != null
                            ? 'Foto Bukti Transfer Siap Dikirim ke Admin'
                            : 'Lampirkan Foto Bukti Transfer QRIS',
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_localProofFile != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      _localProofFile!,
                      height: 140,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                PopButton(
                  label: _localProofFile != null
                      ? 'Ganti Foto Bukti Transfer'
                      : 'Pilih Foto / Screenshot Bukti Transfer',
                  icon: Icons.upload_file_rounded,
                  isPrimary: false,
                  onPressed: () => _pickProofImage(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          PopButton(
            label:
                'Kirim Bukti & Konfirmasi WA (${QrisHelper.adminWhatsAppDisplay})',
            icon: Icons.chat_rounded,
            isPrimary: true,
            backgroundColor: Colors.green.shade700,
            foregroundColor: Colors.white,
            isLoading: _isSubmitting || _isUploadingProof,
            onPressed: (_isSubmitting || _isUploadingProof)
                ? null
                : () => _submitSubscription(openWhatsApp: true),
          ),
          const SizedBox(height: 8),
          PopButton(
            label: 'Kirim Bukti ke Panel Admin Saja',
            icon: Icons.verified_rounded,
            isPrimary: false,
            isLoading: _isSubmitting || _isUploadingProof,
            onPressed: (_isSubmitting || _isUploadingProof)
                ? null
                : () => _submitSubscription(openWhatsApp: false),
          ),
        ],
      ),
    );
  }
}
