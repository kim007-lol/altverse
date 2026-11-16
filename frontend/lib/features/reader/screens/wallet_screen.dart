import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/qris_helper.dart';
import '../../../core/widgets/pop_panel.dart';
import 'payment_webview_screen.dart';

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

  static const List<Map<String, dynamic>> _fallbackPackages = [
    {
      'id': 'pkg_100',
      'name': 'Starter Pack',
      'price_idr': 15000,
      'coins': 100,
      'bonus': 0,
    },
    {
      'id': 'pkg_300',
      'name': 'Popular Pack',
      'price_idr': 42000,
      'coins': 300,
      'bonus': 30,
    },
    {
      'id': 'pkg_500',
      'name': 'Value Pack',
      'price_idr': 65000,
      'coins': 500,
      'bonus': 75,
    },
    {
      'id': 'pkg_1000',
      'name': 'Mega Pack',
      'price_idr': 120000,
      'coins': 1000,
      'bonus': 200,
    },
    {
      'id': 'pkg_2500',
      'name': 'Sultan Pack',
      'price_idr': 275000,
      'coins': 2500,
      'bonus': 600,
    },
  ];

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
      _packages = listData.isNotEmpty ? listData : _fallbackPackages;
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
    if (_packages.isEmpty && mounted) setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService.get(ApiConstants.topupPackages),
        ApiService.get(ApiConstants.topupHistory),
      ]);
      if (!mounted) return;
      final pkgList = results[0].success
          ? _extractListPayload(
              results[0].payload ?? results[0].data,
              const ['data', 'packages'],
            )
          : const <dynamic>[];
      final histList = results[1].success
          ? _extractListPayload(
              results[1].payload ?? results[1].data,
              const ['data', 'orders'],
            )
          : _history;
      setState(() {
        _packages = pkgList.isNotEmpty ? pkgList : _fallbackPackages;
        if (_packages.isNotEmpty &&
            !_packages.any((p) => p is Map && p['id'] == _selectedPkgId)) {
          _selectedPkgId =
              ((_packages.first as Map)['id'] ?? 'pkg_100').toString();
        }
        _history = histList;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (_packages.isEmpty) _packages = _fallbackPackages;
      });
    }
    if (mounted) setState(() => _isLoading = false);
  }

  Map<String, dynamic> get _selectedPackage {
    if (_packages.isEmpty) return _fallbackPackages.first;
    for (final p in _packages) {
      if (p is Map && p['id'] == _selectedPkgId) {
        return Map<String, dynamic>.from(p);
      }
    }
    return Map<String, dynamic>.from(_packages.first as Map);
  }

  Future<void> _buyPackage(Map<String, dynamic> pkg) async {
    setState(() => _selectedPkgId = (pkg['id'] ?? 'pkg_100').toString());
    final priceIdr = (pkg['price_idr'] as num?)?.toInt() ?? 15000;
    final coins = (pkg['coins'] as num?)?.toInt() ?? 10;
    final bonus = (pkg['bonus'] as num?)?.toInt() ?? 0;
    final totalCoins = coins + bonus;
    final pkgName = (pkg['name'] ?? '$coins Coins').toString();

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    String? orderId;
    String? redirectUrl;
    String? errMsg;

    try {
      final response = await ApiService.post(
        ApiConstants.topupCreate,
        body: {'package_id': pkg['id']},
      );
      if (response.success && response.payload is Map) {
        final data = response.payload as Map;
        final srvOrder = data['order_id']?.toString().trim();
        if (srvOrder != null && srvOrder.isNotEmpty) {
          orderId = srvOrder;
        }
        redirectUrl =
            (data['payment_url'] ?? data['snap_url'])?.toString();
      } else {
        errMsg = response.message.isNotEmpty
            ? response.message
            : 'Gagal membuat nomor pemesanan top-up.';
      }
    } catch (_) {
      errMsg = 'Koneksi bermasalah saat membuat order top-up. Coba lagi.';
    }

    if (!mounted) return;
    Navigator.pop(context); // tutup loading

    final confirmedOrderId = orderId ?? '';
    if (confirmedOrderId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errMsg ?? 'Nomor pemesanan tidak valid dari server. Coba lagi.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // Refresh riwayat top-up agar order baru langsung tercatat.
    _loadData();

    if (redirectUrl != null &&
        redirectUrl.isNotEmpty &&
        redirectUrl.startsWith('http')) {
      final didPay = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentWebViewScreen(
            redirectUrl: redirectUrl!,
            orderId: confirmedOrderId,
          ),
        ),
      );
      if (didPay == true && mounted) {
        _checkPaymentAndRefresh(confirmedOrderId);
      }
      return;
    }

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
        title: 'Top-Up $totalCoins Coins ($pkgName)',
        itemLabel: '$pkgName ($totalCoins Coins)',
        amountIdr: priceIdr,
        orderOrRefId: confirmedOrderId,
        onDone: () {
          _loadData();
        },
      ),
    );
  }

  Future<void> _checkPaymentAndRefresh(String? orderId) async {
    if (orderId == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final response = await ApiService.get(ApiConstants.topupStatus(orderId));

      if (!mounted) return;
      Navigator.pop(context);

      final status = response.payload?['status'];
      if (status == 'paid' || status == 'success') {
        context.read<AuthProvider>().refreshProfile();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pembayaran berhasil! Coin telah ditambahkan.'),
            backgroundColor: Colors.green,
          ),
        );
        _loadData();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Status pembayaran: $status. Jika sudah mengunggah bukti bayar, tunggu verifikasi Admin di panel.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (_) {
      if (mounted) Navigator.pop(context);
    }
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
    final user = context.watch<AuthProvider>().user;
    final coins = user?['coins'] ?? 0;
    final selectedPkg = _selectedPackage;
    final selectedPrice = (selectedPkg['price_idr'] as num?)?.toInt() ?? 130000;
    final selectedCoins = (selectedPkg['coins'] as num?)?.toInt() ?? 100;
    final selectedBonus = (selectedPkg['bonus'] as num?)?.toInt() ?? 0;
    final selectedLabel =
        '${selectedPkg['name'] ?? 'Paket'} (${selectedCoins + selectedBonus} Coins)';

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        title: Text(
          'My Wallet & Top-Up Koin',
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
                              label: 'SALDO UTAMA PEMBACA',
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
                                  'AU Reader Coins',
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

                  // ── Top-Up Packages ──
                  const PopSectionTitle(
                    title: '1. Pilih Paket Top-Up Koin',
                    subtitle:
                        'Pilih nominal koin terlebih dahulu, lalu tekan Bayar untuk memunculkan modal QRIS',
                  ),
                  const SizedBox(height: 10),
                  ..._packages.map((pkg) => _buildPackageCard(pkg, tokens)),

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
                              'Paket Terpilih',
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
                              'Total Pembayaran QRIS',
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
                          label:
                              'Lanjut Bayar QRIS • Rp ${_formatNumber(selectedPrice)}',
                          icon: Icons.qr_code_2_rounded,
                          isPrimary: true,
                          onPressed: () => _buyPackage(selectedPkg),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ── Transaction History ──
                  const PopSectionTitle(
                    title: 'Riwayat Top-Up',
                    subtitle: 'Daftar transaksi coin kamu sebelumnya',
                  ),
                  const SizedBox(height: 10),
                  if (_history.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Belum ada riwayat top-up',
                          style: TextStyle(
                            color: tokens.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    )
                  else
                    ..._history.map((h) => _buildHistoryTile(h, tokens)),
                ],
              ),
            ),
    );
  }

  Widget _buildPackageCard(dynamic pkg, AppThemeTokens tokens) {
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
                    '${pkgMap['coins']} Coins (${pkgMap['name'] ?? 'Paket'})',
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

  Widget _buildHistoryTile(dynamic h, AppThemeTokens tokens) {
    final status = (h['status'] ?? '').toString();
    final isSuccess = status == 'paid' || status == 'success';
    final statusColor = isSuccess
        ? Colors.green[700]!
        : (status == 'pending' ? Colors.orange[800]! : Colors.red[700]!);
    final statusLabel = isSuccess
        ? 'Berhasil'
        : (status == 'pending' ? 'Menunggu' : status.toUpperCase());
    final orderId = (h['order_id'] ?? '').toString();
    final proofUrl = (h['proof_url'] ?? '').toString();
    final hasProof = proofUrl.isNotEmpty;
    final coinsVal = h['coins'] ?? h['coins_requested'] ?? 0;
    final amountIdr = (h['amount_idr'] as num?)?.toInt() ?? 0;
    final isProOrder = orderId.startsWith('PRO-');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PopPanel(
        onTap: status == 'pending' && orderId.isNotEmpty
            ? () {
                final itemLabel = isProOrder
                    ? 'Author Pro ($coinsVal Hari)'
                    : '$coinsVal Coins';
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: tokens.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(24)),
                    side: BorderSide(
                      color: tokens.border,
                      width: tokens.borderWidth,
                    ),
                  ),
                  builder: (_) => QrisPaymentBottomSheet(
                    title: 'Pembayaran $itemLabel',
                    itemLabel: itemLabel,
                    amountIdr: amountIdr,
                    orderOrRefId: orderId,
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
                        ? 'Author Pro ($coinsVal Hari)'
                        : '$coinsVal Coins',
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: tokens.textPrimary,
                    ),
                  ),
                  Text(
                    'Rp ${_formatNumber(amountIdr)}${orderId.isNotEmpty ? " • $orderId" : ""}',
                    style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                  ),
                  if (status == 'pending') ...[
                    const SizedBox(height: 4),
                    Text(
                      hasProof
                          ? 'Bukti TF Terkirim • Ketuk untuk lihat/ubah'
                          : 'Ketuk untuk unggah foto bukti TF',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: hasProof
                            ? Colors.green.shade700
                            : tokens.accent,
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
