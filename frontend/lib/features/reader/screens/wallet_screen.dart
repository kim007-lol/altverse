import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/qris_helper.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../author/screens/author_pro_screen.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  List<dynamic> _packages = [];
  List<dynamic> _history = [];
  bool _isLoading = true;
  String _selectedPkgId = 'pkg_100';

  List<dynamic> _validPackages(List<dynamic> rows) => rows.where((row) {
    if (row is! Map || '${row['id'] ?? ''}'.trim().isEmpty) return false;
    final price = row['price_idr'];
    final coins = row['coins'];
    final bonus = row['bonus'] ?? 0;
    return price is num && price.isFinite && price > 0 &&
        coins is num && coins.isFinite && coins > 0 &&
        bonus is num && bonus.isFinite && bonus >= 0;
  }).toList();

  List<dynamic> _extractListPayload(dynamic raw, List<String> keys) {
    if (raw is List) return List<dynamic>.from(raw);
    if (raw is Map) {
      for (final key in keys) {
        final v = raw[key];
        if (v is List) return List<dynamic>.from(v);
      }
    }
    return const [];
  }

  @override
  void initState() {
    super.initState();
    final cachedPkgs = ApiService.getCached(ApiConstants.topupPackages);
    final cachedHist = ApiService.getCached(ApiConstants.topupHistory);
    if (cachedPkgs != null && cachedPkgs.success) {
      final listData = _extractListPayload(
        cachedPkgs.payload ?? cachedPkgs.data,
        const ['data', 'packages'],
      );
      _packages = _validPackages(listData);
      _isLoading = false;
    }
    if (cachedHist != null && cachedHist.success) {
      _history = _extractListPayload(
        cachedHist.payload ?? cachedHist.data,
        const ['data', 'orders'],
      );
      _isLoading = false;
    }
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final results = await Future.wait([
        ApiService.get(ApiConstants.topupPackages, forceRefresh: true),
        ApiService.get(ApiConstants.topupHistory, forceRefresh: true),
      ]);
      if (!mounted) return;
      final pkgList = results[0].success
          ? _extractListPayload(results[0].payload ?? results[0].data, const [
              'data',
              'packages',
            ])
          : const <dynamic>[];
      final histList = results[1].success
          ? _extractListPayload(results[1].payload ?? results[1].data, const [
              'data',
              'orders',
            ])
          : _history;
      setState(() {
        _packages = _validPackages(pkgList);
        if (_packages.isNotEmpty &&
            !_packages.any((p) => p is Map && p['id'] == _selectedPkgId)) {
          _selectedPkgId = ((_packages.first as Map)['id'] ?? 'pkg_100')
              .toString();
        }
        _history = histList;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _packages = []);
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Map<String, dynamic> get _selectedPackage {
    if (_packages.isEmpty) return const {};
    for (final p in _packages) {
      if (p is Map && p['id'] == _selectedPkgId) {
        return Map<String, dynamic>.from(p);
      }
    }
    return Map<String, dynamic>.from(_packages.first as Map);
  }

  Future<void> _buyPackage(Map<String, dynamic> pkg) async {
    if (_packages.isEmpty || _validPackages([pkg]).isEmpty) return;
    setState(() => _selectedPkgId = (pkg['id'] ?? 'pkg_100').toString());
    final s = AppStrings.current;
    final priceIdr = (pkg['price_idr'] as num?)?.toInt() ?? 15000;
    final coins = (pkg['coins'] as num?)?.toInt() ?? 10;
    final bonus = (pkg['bonus'] as num?)?.toInt() ?? 0;
    final totalCoins = coins + bonus;
    final pkgName = (pkg['name'] ?? s.tr('$coins Coins', '$coins Koin')).toString();

    if (!mounted) return;
    final shouldContinue = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final ds = dialogContext.strings;
        return AlertDialog(
          title: Text(ds.tr('Confirm Top-Up', 'Konfirmasi top-up')),
          content: Text(
            ds.tr(
              'Package: $pkgName\n'
              'Coins received: $totalCoins\n'
              'Total payment: Rp ${_formatNumber(priceIdr)}\n\n'
              'A new order will be created after you tap Continue to Pay. '
              'Coins are credited once payment is verified.',
              'Paket: $pkgName\n'
              'Koin diterima: $totalCoins\n'
              'Total pembayaran: Rp ${_formatNumber(priceIdr)}\n\n'
              'Order baru akan dibuat setelah kamu memilih Lanjut Bayar. '
              'Koin masuk setelah pembayaran diverifikasi.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(ds.back),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(ds.tr('Continue to Pay', 'Lanjut Bayar')),
            ),
          ],
        );
      },
    );
    if (shouldContinue != true || !mounted || _packages.isEmpty) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    String? orderId;
    String? errMsg;
    var confirmedAmountIdr = priceIdr;
    DateTime? expiresAt;

    try {
      final response = await ApiService.post(
        ApiConstants.topupCreate,
        body: {'package_id': pkg['id'], 'payment_method': 'manual_qris'},
      );
      if (response.success && response.payload is Map) {
        final data = response.payload as Map;
        final srvOrder = data['order_id']?.toString().trim();
        if (srvOrder != null && srvOrder.isNotEmpty) {
          orderId = srvOrder;
        }
        confirmedAmountIdr = (data['amount_idr'] as num?)?.toInt() ?? priceIdr;
        expiresAt = QrisHelper.paymentDeadline(data['expires_at']);
      } else {
        errMsg = response.message.isNotEmpty
            ? response.message
            : s.tr('Failed to create top-up order.', 'Gagal membuat nomor pemesanan top-up.');
      }
    } catch (_) {
      errMsg = s.tr(
        'Connection problem while creating top-up order. Please try again.',
        'Koneksi bermasalah saat membuat order top-up. Coba lagi.',
      );
    }

    if (!mounted) return;
    Navigator.pop(context); // tutup loading

    final confirmedOrderId = orderId ?? '';
    if (confirmedOrderId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            errMsg ??
                s.tr(
                  'Invalid order ID from server. Please try again.',
                  'Nomor pemesanan tidak valid dari server. Coba lagi.',
                ),
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Refresh riwayat top-up agar order baru langsung tercatat.
    _loadData();

    // Tampilkan Sheet QRIS Dinamis himstore (harga otomatis sesuai paket koin)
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
        title: s.tr('Top-Up $totalCoins Coins ($pkgName)', 'Top-Up $totalCoins Koin ($pkgName)'),
        itemLabel: s.tr('$pkgName ($totalCoins Coins)', '$pkgName ($totalCoins Koin)'),
        amountIdr: confirmedAmountIdr,
        orderOrRefId: confirmedOrderId,
        expiresAt: expiresAt,
        onDone: () {
          _loadData();
        },
      ),
    );
  }

  String _formatNumber(dynamic number) {
    return number.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final user = context.watch<AuthProvider>().user;
    final coins = user?['coins'] ?? 0;
    final selectedPkg = _selectedPackage;
    final selectedPrice = (selectedPkg['price_idr'] as num?)?.toInt() ?? 0;
    final selectedCoins = (selectedPkg['coins'] as num?)?.toInt() ?? 0;
    final selectedBonus = (selectedPkg['bonus'] as num?)?.toInt() ?? 0;
    final selectedLabel =
        '${selectedPkg['name'] ?? s.tr('Package', 'Paket')} (${selectedCoins + selectedBonus} ${s.tr('Coins', 'Koin')})';

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        title: Text(
          s.walletTitle,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontWeight: FontWeight.w700,
            fontSize: 18,
            color: tokens.textPrimary,
          ),
        ),
        backgroundColor: tokens.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: tokens.accent))
          : RefreshIndicator(
              color: tokens.accent,
              onRefresh: () async {
                await context.read<AuthProvider>().refreshProfile();
                await _loadData();
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // ── Coin Balance PopPanel Card ──
                  PopPanel(
                    padding: const EdgeInsets.all(20),
                    borderRadius: tokens.cardRadius,
                    shadowOffset: const Offset(4, 4),
                    borderWidth: tokens.borderWidth,
                    backgroundColor: tokens.surface,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            PopTag(
                              label: s.walletCoinBalance.toUpperCase(),
                              isAccent: true,
                              fontSize: 10,
                            ),
                            const Spacer(),
                            Icon(
                              Icons.account_balance_wallet_rounded,
                              color: tokens.accent,
                              size: 20,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: tokens.border,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.monetization_on_rounded,
                                color: Colors.amber,
                                size: 32,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _formatNumber(coins),
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    fontSize: 32,
                                    fontWeight: FontWeight.w800,
                                    color: tokens.textPrimary,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                Text(
                                  s.tr('AltVerse Coins', 'Koin AltVerse'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: tokens.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  if (_packages.isEmpty) ...[
                    PopPanel(
                      child: Column(
                        children: [
                          Text(s.tr('Unable to load top-up packages.', 'Paket top-up belum dapat dimuat.')),
                          const SizedBox(height: 12),
                          ElevatedButton(onPressed: _loadData, child: Text(s.retry)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ] else ...[
                  // ── Top-Up Packages ──
                  PopSectionTitle(
                    title: s.tr('1. Select Coin Package', '1. Pilih Paket Top-Up Koin'),
                    subtitle: s.tr(
                      'Choose a coin amount first, then tap Pay via QRIS to open the payment sheet',
                      'Pilih nominal koin terlebih dahulu, lalu tekan Bayar untuk memunculkan modal QRIS',
                    ),
                  ),
                  const SizedBox(height: 10),
                  ..._packages.map((pkg) => _buildPackageCard(pkg, tokens, s)),

                  const SizedBox(height: 16),

                  // ── Ringkasan Paket Dipilih + Tombol Munculkan Modal QRIS ──
                  PopPanel(
                    padding: const EdgeInsets.all(14),
                    borderRadius: tokens.cardRadius,
                    shadowOffset: const Offset(3, 3),
                    backgroundColor: tokens.surfaceSecondary,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              s.tr('Selected Package', 'Paket Terpilih'),
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              selectedLabel,
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              s.tr('QRIS Payment Total', 'Total Pembayaran QRIS'),
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Rp ${_formatNumber(selectedPrice)}',
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: tokens.accent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        PopButton(
                          label: s.walletPayWithQris,
                          icon: Icons.qr_code_2_rounded,
                          isPrimary: true,
                          onPressed: () => _buyPackage(selectedPkg),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                  ],

                  // ── Transaction History ──
                  PopSectionTitle(
                    title: s.tr('Top-Up History', 'Riwayat Top-Up'),
                    subtitle: s.tr('Your previous coin transactions', 'Daftar transaksi coin kamu sebelumnya'),
                  ),
                  const SizedBox(height: 10),
                  if (_history.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          s.tr('No top-up history yet', 'Belum ada riwayat top-up'),
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    )
                  else
                    ..._history.map((h) => _buildHistoryTile(h, tokens, s)),

                  const SizedBox(height: 20),

                  // ── Author Pro Upgrade Card (discoverable from both Reader & Author modes) ──
                  PopPanel(
                    padding: const EdgeInsets.all(16),
                    borderRadius: tokens.cardRadius,
                    shadowOffset: const Offset(3, 3),
                    borderWidth: tokens.borderWidth,
                    backgroundColor: tokens.surface,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: tokens.accent.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: tokens.border,
                                  width: 1.5,
                                ),
                              ),
                              child: Icon(
                                Icons.workspace_premium_rounded,
                                color: tokens.accent,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'AltVerse Author Pro',
                                        style: TextStyle(
                                          fontFamily: tokens.displayFamily,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                      if (user?['is_author_pro'] == true) ...[
                                        const SizedBox(width: 8),
                                        PopTag(
                                          label: s.tr('PRO ACTIVE', 'PRO AKTIF'),
                                          isAccent: true,
                                          fontSize: 9,
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    s.tr(
                                      'Unlock unlimited Modern Studio scenes (Free limit: 15), custom call audio, extended analytics, and creator banner.',
                                      'Buka adegan Modern Studio tanpa batas (batas Free: 15), audio panggilan kustom, analitik lengkap, dan banner kreator.',
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: tokens.textSecondary,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        PopButton(
                          label: user?['is_author_pro'] == true
                              ? s.tr('Manage Author Pro', 'Kelola Author Pro')
                              : s.tr('View Author Pro Plans', 'Lihat Paket Author Pro'),
                          icon: Icons.auto_awesome_rounded,
                          isPrimary: false,
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AuthorProScreen(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildPackageCard(dynamic pkg, AppThemeTokens tokens, AppStrings s) {
    final pkgMap = Map<String, dynamic>.from(pkg as Map);
    final id = (pkgMap['id'] ?? '').toString();
    final isSelected = id == _selectedPkgId;
    final bonus = (pkgMap['bonus'] as num?)?.toInt() ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PopPanel(
        onTap: () => setState(() => _selectedPkgId = id),
        padding: const EdgeInsets.all(14),
        borderRadius: tokens.cardRadius,
        shadowOffset: isSelected ? const Offset(4, 4) : const Offset(2.5, 2.5),
        borderWidth: tokens.borderWidth,
        backgroundColor: isSelected
            ? tokens.accent.withValues(alpha: 0.1)
            : tokens.surface,
        child: Row(
          children: [
            Icon(
              isSelected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: isSelected ? tokens.accent : tokens.textSecondary,
              size: 20,
            ),
            const SizedBox(width: 10),
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.border, width: 1.5),
              ),
              child: const Icon(
                Icons.monetization_on_rounded,
                color: Colors.amber,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.tr(
                      '${pkgMap['coins']} Coins (${pkgMap['name'] ?? 'Package'})',
                      '${pkgMap['coins']} Koin (${pkgMap['name'] ?? 'Paket'})',
                    ),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: tokens.textPrimary,
                    ),
                  ),
                  if (bonus > 0) ...[
                    const SizedBox(height: 2),
                    PopTag(
                      label: '+$bonus bonus',
                      isAccent: true,
                      fontSize: 9.5,
                    ),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.accent,
                borderRadius: BorderRadius.circular(tokens.buttonRadius),
                border: Border.all(color: tokens.border, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: tokens.border,
                    offset: const Offset(2, 2),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Text(
                'Rp ${_formatNumber(pkgMap['price_idr'])}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryTile(dynamic h, AppThemeTokens tokens, AppStrings s) {
    final status = (h['status'] ?? '').toString();
    final isSuccess = status == 'paid' || status == 'success';
    final statusColor = isSuccess
        ? Colors.green[700]!
        : (status == 'pending' ? Colors.orange[800]! : Colors.red[700]!);
    final statusLabel = isSuccess
        ? s.tr('Success', 'Berhasil')
        : (status == 'pending' ? s.tr('Pending', 'Menunggu') : status.toUpperCase());
    final orderId = (h['order_id'] ?? '').toString();
    final proofUrl = (h['proof_url'] ?? '').toString();
    final hasProof = QrisHelper.isUploadedProofUrl(proofUrl);
    final coinsVal = h['coins'] ?? h['coins_requested'] ?? 0;
    final amountIdr = (h['amount_idr'] as num?)?.toInt() ?? 0;
    final isProOrder = orderId.startsWith('PRO-');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PopPanel(
        onTap: status == 'pending' && orderId.isNotEmpty
            ? () {
                final itemLabel = isProOrder
                    ? s.tr('Author Pro ($coinsVal Days)', 'Author Pro ($coinsVal Hari)')
                    : s.tr('$coinsVal Coins', '$coinsVal Koin');
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: tokens.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    side: BorderSide(
                      color: tokens.border,
                      width: tokens.borderWidth,
                    ),
                  ),
                  builder: (_) => QrisPaymentBottomSheet(
                    title: s.tr('Payment: $itemLabel', 'Pembayaran $itemLabel'),
                    itemLabel: itemLabel,
                    amountIdr: amountIdr,
                    orderOrRefId: orderId,
                    expiresAt: QrisHelper.paymentDeadline(h['expires_at']),
                    initialProofUrl: proofUrl,
                    onDone: _loadData,
                  ),
                );
              }
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(1.5, 1.5),
        borderWidth: tokens.borderWidth,
        backgroundColor: tokens.surface,
        child: Row(
          children: [
            Icon(
              isSuccess ? Icons.check_circle_rounded : Icons.pending_rounded,
              color: statusColor,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isProOrder
                        ? s.tr('Author Pro ($coinsVal Days)', 'Author Pro ($coinsVal Hari)')
                        : s.tr('$coinsVal Coins', '$coinsVal Koin'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: tokens.textPrimary,
                    ),
                  ),
                  Text(
                    'Rp ${_formatNumber(amountIdr)}${orderId.isNotEmpty ? " • $orderId" : ""}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                  if (status == 'pending') ...[
                    const SizedBox(height: 4),
                    Text(
                      hasProof
                          ? s.tr(
                              'Transfer proof sent • Tap to view or change',
                              'Bukti TF Terkirim • Ketuk untuk lihat/ubah',
                            )
                          : s.tr(
                              'Tap to upload transfer proof',
                              'Ketuk untuk unggah foto bukti TF',
                            ),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: hasProof ? Colors.green.shade700 : tokens.accent,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: tokens.border, width: 1.2),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  color: statusColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
