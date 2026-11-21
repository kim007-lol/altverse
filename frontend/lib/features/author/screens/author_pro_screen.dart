import 'package:flutter/material.dart';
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
  bool _isLoading = true;
  String? _loadError;
  bool _isSubmitting = false;
  bool _isPro = MoneyRules.current.isAuthorPro;
  bool _isLifetime = false;
  int _daysLeft = MoneyRules.current.authorProDaysLeft;
  String _expiryLabel = MoneyRules.current.formattedProExpiry;

  String _selectedPackageId = 'pro_3m';
  Map<String, dynamic>? _submittedOrder;

  List<Map<String, dynamic>> _packages = [];

  @override
  void initState() {
    super.initState();
    _fetchStatus();
  }

  Future<void> _fetchStatus() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    await MoneyRules.refresh();
    if (!mounted) return;
    try {
      final res = await ApiService.get(ApiEndpoints.authorProStatus, forceRefresh: true);
      if (!mounted) return;
      _loadError = 'Paket Author Pro belum berhasil dimuat. Periksa koneksi dan coba lagi.';
      if (res.success && res.payload is Map) {
        final data = res.payload as Map;
        final rawPackages = data['packages'];
        if (rawPackages is List && rawPackages.isNotEmpty) {
          _packages = rawPackages
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((p) => p['id'] is String && (p['id'] as String).isNotEmpty && p['price_idr'] is num && (p['price_idr'] as num) > 0)
              .toList();
          if (_packages.isNotEmpty) _loadError = null;
          if (!_packages.any((p) => p['id'] == _selectedPackageId) &&
              _packages.isNotEmpty) {
            _selectedPackageId = (_packages.first['id'] ?? 'pro_3m').toString();
          }
        }
        _isPro = data['is_author_pro'] == true;
        _isLifetime = data['is_lifetime'] == true;
        _daysLeft =
            (data['days_left'] as num?)?.toInt() ??
            MoneyRules.current.authorProDaysLeft;
        if (_daysLeft >= 3650) {
          _isLifetime = true;
        }
        final rawUntil = data['author_pro_until']?.toString();
        if (rawUntil != null && rawUntil.isNotEmpty) {
          final dt = DateTime.tryParse(rawUntil);
          if (dt != null) {
            final d = dt.toLocal();
            const months = [
              'Jan',
              'Feb',
              'Mar',
              'Apr',
              'Mei',
              'Jun',
              'Jul',
              'Agu',
              'Sep',
              'Okt',
              'Nov',
              'Des',
            ];
            _expiryLabel = '${d.day} ${months[d.month - 1]} ${d.year}';
          }
        }
        if (data['pending_order'] is Map) {
          final pending = Map<String, dynamic>.from(
            data['pending_order'] as Map,
          );
          _submittedOrder = {
            ...pending,
            'reference_code': pending['order_id'] ?? pending['reference_code'],
            'total_transfer_idr': pending['amount_idr'],
            'proof_url': pending['proof_url'],
          };
        } else {
          _submittedOrder = null;
        }
      }
    } catch (_) {
      if (!mounted) return;
      _loadError = 'Paket Author Pro belum berhasil dimuat. Periksa koneksi dan coba lagi.';
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Map<String, dynamic> get _selectedPackage {
    if (_packages.isEmpty) return const {};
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

  Future<void> _confirmAndSubscribe() async {
    if (_loadError != null || _packages.isEmpty || _isSubmitting) return;
    final pkg = _selectedPackage;
    final name = (pkg['name'] ?? 'Author Pro').toString();
    final amount = (pkg['price_idr'] as num?)?.toInt() ?? 0;
    final shouldContinue = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Konfirmasi paket Author Pro'),
        content: Text(
          'Paket: $name\n'
          'Total pembayaran: Rp ${_formatIdr(amount)}\n\n'
          'Order pembayaran akan dibuat setelah kamu memilih Lanjut Bayar. '
          'Status Pro aktif setelah pembayaran diverifikasi Admin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Lanjut Bayar'),
          ),
        ],
      ),
    );
    if (shouldContinue != true || !mounted) return;

    await _submitSubscription();
  }

  Future<void> _submitSubscription() async {
    setState(() => _isSubmitting = true);
    try {
      final res = await ApiService.post(
        ApiEndpoints.authorProSubscribe,
        body: {
          'package_id': _selectedPackageId,
          'payment_note': 'Order dibuat dari aplikasi AltVerse.',
        },
      );
      if (!mounted) return;
      if (res.success && res.payload is Map) {
        final orderData = Map<String, dynamic>.from(res.payload as Map);
        final refCode =
            (orderData['reference_code'] ?? orderData['order_id'] ?? '')
                .toString()
                .trim();
        if (refCode.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Order belum memiliki nomor referensi. Coba lagi.'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
        orderData['reference_code'] = refCode;
        setState(() {
          _submittedOrder = orderData;
        });
        await _openPaymentSheet(orderData);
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal mengirim konfirmasi. Periksa koneksi Anda.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _openPaymentSheet(Map<String, dynamic> order) async {
    final reference = (order['reference_code'] ?? order['order_id'] ?? '')
        .toString()
        .trim();
    if (reference.isEmpty) return;
    final amount = (order['total_transfer_idr'] ?? order['amount_idr']) is num
        ? ((order['total_transfer_idr'] ?? order['amount_idr']) as num).toInt()
        : ((order['base_price_idr'] as num?)?.toInt() ??
              (_selectedPackage['price_idr'] as num?)?.toInt() ??
              0);
    final packageName =
        (order['package_name'] ?? _selectedPackage['name'] ?? 'Author Pro')
            .toString();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.tokensOf(context).surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(
          color: AppTheme.tokensOf(context).border,
          width: AppTheme.tokensOf(context).borderWidth,
        ),
      ),
      builder: (_) => QrisPaymentBottomSheet(
        title: 'Author Pro • $packageName',
        itemLabel: packageName,
        amountIdr: amount,
        orderOrRefId: reference,
        expiresAt: QrisHelper.paymentDeadline(order['expires_at']),
        initialProofUrl: order['proof_url']?.toString(),
        onDone: () => _fetchStatus(),
      ),
    );
    if (mounted) await _fetchStatus();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final pkg = _selectedPackage;
    final basePrice = (pkg['price_idr'] as num?)?.toInt() ?? 0;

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
          : _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_loadError!, textAlign: TextAlign.center),
                    TextButton(onPressed: _fetchStatus, child: const Text('Coba lagi')),
                  ],
                ),
              ),
            )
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
                      'Dirancang untuk kreator AU Classic & AU Modern Interaktif',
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
                ),
              ],
            ),
    );
  }

  Widget _buildStatusHeroCard(AppThemeTokens tokens) {
    if (_isPro) {
      final isLifetimeActive = _isLifetime || _daysLeft >= 3650;
      final progress = isLifetimeActive
          ? 1.0
          : (_daysLeft / 30).clamp(0.08, 1.0);
      return PopPanel(
        padding: const EdgeInsets.all(18),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(4, 4),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PopTag(
                label: 'STATUS: AUTHOR REGULER (FREE)',
                icon: Icons.info_outline_rounded,
                isAccent: false,
                fontSize: 9.5,
              ),
              PopTag(
                label: 'PAKET AUTHOR PRO',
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
                    'Pilih paket di bawah untuk melihat harga terbaru. Dengan Author Pro, penarikan dana bebas potongan platform.',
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
  }) {
    final pkgName = (pkg['name'] ?? 'Author Pro').toString();
    final pendingOrder = _submittedOrder;

    if (pendingOrder != null) {
      final reference =
          (pendingOrder['reference_code'] ?? pendingOrder['order_id'] ?? '')
              .toString();
      final amountValue =
          pendingOrder['total_transfer_idr'] ??
          pendingOrder['amount_idr'] ??
          pendingOrder['base_price_idr'];
      final amount = amountValue is num ? amountValue.toInt() : basePrice;
      final orderPackage = (pendingOrder['package_name'] ?? pkgName).toString();
      final proofUrl = (pendingOrder['proof_url'] ?? '').toString().trim();
      final hasProof = proofUrl.isNotEmpty;

      return PopPanel(
        padding: const EdgeInsets.all(18),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PopTag(
              label: hasProof
                  ? 'MENUNGGU VERIFIKASI ADMIN'
                  : 'ORDER PEMBAYARAN DIBUAT',
              icon: Icons.hourglass_top_rounded,
              isAccent: true,
              fontSize: 9.5,
            ),
            const SizedBox(height: 12),
            Text(
              hasProof
                  ? 'Bukti pembayaran sudah terkirim'
                  : 'Lanjutkan pembayaran Author Pro',
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Paket: $orderPackage\nNomor pesanan: $reference\nNominal: Rp ${_formatIdr(amount)}\n\n'
              '${hasProof ? 'Admin akan memverifikasi pembayaran. Pro baru aktif setelah pembayaran disetujui.' : 'Buka QRIS untuk membayar dan unggah screenshot bukti. Status Pro aktif setelah pembayaran disetujui Admin.'}',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            PopButton(
              label: hasProof
                  ? 'Lihat status & konfirmasi'
                  : 'Lanjutkan ke QRIS',
              icon: Icons.qr_code_2_rounded,
              isPrimary: true,
              onPressed: () => _openPaymentSheet(pendingOrder),
            ),
          ],
        ),
      );
    }

    return PopPanel(
      padding: const EdgeInsets.all(18),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(3, 3),
      backgroundColor: tokens.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            pkgName,
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Total pembayaran QRIS',
            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            'Rp ${_formatIdr(basePrice)}',
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: tokens.accent,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Kamu akan melihat ringkasan pesanan sebelum order dibuat. Pembayaran diverifikasi Admin sebelum status Pro aktif.',
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          PopButton(
            label: 'Lanjut Bayar',
            icon: Icons.qr_code_2_rounded,
            isPrimary: true,
            isLoading: _isSubmitting,
            onPressed: _isSubmitting ? null : _confirmAndSubscribe,
          ),
        ],
      ),
    );
  }
}
