import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/money_rules.dart';
import '../../../core/utils/user_message.dart';
import 'author_pro_screen.dart';

class WithdrawalScreen extends StatefulWidget {
  const WithdrawalScreen({super.key});

  @override
  State<WithdrawalScreen> createState() => _WithdrawalScreenState();
}

class _WithdrawalScreenState extends State<WithdrawalScreen> {
  List<dynamic> _withdrawals = [];
  bool _isLoading = true;
  String? _loadError;

  // Aturan uang diambil dari settings platform di backend lewat MoneyRules
  // (GET /wallet). Nilai awal adalah fallback kanonik 80 / 1.000 / 20% yang
  // sama dengan default server, jadi layar tetap masuk akal sebelum fetch selesai.
  int _exchangeRate = MoneyRules.current.exchangeRate;
  int _minWithdrawal = MoneyRules.current.minWithdrawalCoins;
  int _feePercent = MoneyRules.current.withdrawalFeePercent;
  bool _isPro = MoneyRules.current.isAuthorPro;

  @override
  void initState() {
    super.initState();
    _loadWithdrawals();
    _loadMoneyRules();
  }

  /// Menyimpan aturan terbaru di state supaya UI ikut berubah bila admin
  /// menyesuaikan kurs/minimum/fee.
  Future<void> _loadMoneyRules() async {
    final rules = await MoneyRules.refresh();
    if (!mounted) return;
    setState(() {
      _exchangeRate = rules.exchangeRate;
      _minWithdrawal = rules.minWithdrawalCoins;
      _feePercent = rules.withdrawalFeePercent;
      _isPro = rules.isAuthorPro;
    });
  }

  Future<void> _loadWithdrawals() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final response = await ApiService.get(ApiConstants.withdrawals);
      if (!mounted) return;
      setState(() {
        if (response.success && response.payload is List) {
          _withdrawals = List<dynamic>.from(response.payload as List);
          _loadError = null;
        } else {
          _loadError = AppStrings.current.tr(
            'Failed to load withdrawal history. Check your connection and try again.',
            'Riwayat penarikan belum berhasil dimuat. Periksa koneksi dan coba lagi.',
          );
        }
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = AppStrings.current.tr(
          'Failed to load withdrawal history. Check your connection and try again.',
          'Riwayat penarikan belum berhasil dimuat. Periksa koneksi dan coba lagi.',
        );
      });
    }
  }

  /// Rupiah bersih setelah potongan penarikan; harus sama dengan hitungan server.
  int _netIdr(int coins) =>
      (coins * _exchangeRate * (100 - _feePercent) / 100).round();

  String _formatNumber(dynamic number) {
    return number.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
  }

  void _showWithdrawDialog() {
    final s = context.strings;
    final user = context.read<AuthProvider>().user;
    final coins = user?['coins'] ?? 0;
    final amountController = TextEditingController();
    final bankNameController = TextEditingController();
    final bankAccountController = TextEditingController();
    final bankHolderController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    int estimatedIdr = 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 24, right: 24, top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40, height: 4,
                      decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(s.withdrawalTitle, style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(
                    s.tr(
                      'Available balance: ${_formatNumber(coins)} Coins',
                      'Saldo tersedia: ${_formatNumber(coins)} Koin',
                    ),
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.tr(
                      'Minimum withdrawal: $_minWithdrawal Coins',
                      'Minimum penarikan: $_minWithdrawal Koin',
                    ),
                    style: const TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.tr(
                      'Rate: 1 Coin = Rp $_exchangeRate (${_isPro ? 'Author Pro, 0% fee' : 'Platform fee $_feePercent%'})',
                      'Kurs: 1 Koin = Rp $_exchangeRate (${_isPro ? 'Author Pro, tanpa potongan' : 'Potongan platform $_feePercent%'})',
                    ),
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 20),

                  TextFormField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: s.withdrawalAmountLabel,
                      hintText: 'Min. $_minWithdrawal',
                      prefixIcon: const Icon(Icons.monetization_on),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      suffixText: estimatedIdr > 0 ? '≈ Rp ${_formatNumber(estimatedIdr)}' : null,
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return s.requiredField;
                      final amount = int.tryParse(v) ?? 0;
                      if (amount < _minWithdrawal) {
                        return s.tr(
                          'Minimum $_minWithdrawal Coins',
                          'Minimum $_minWithdrawal Koin',
                        );
                      }
                      if (amount > coins) {
                        return s.tr('Insufficient balance', 'Saldo tidak cukup');
                      }
                      return null;
                    },
                    onChanged: (v) {
                      final amount = int.tryParse(v) ?? 0;
                      setModalState(() => estimatedIdr = _netIdr(amount));
                    },
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: bankNameController,
                    decoration: InputDecoration(
                      labelText: s.withdrawalBankNameLabel,
                      hintText: s.tr(
                        'BCA, BNI, Mandiri, BRI, etc.',
                        'BCA, BNI, Mandiri, BRI, dll',
                      ),
                      prefixIcon: const Icon(Icons.account_balance),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v == null || v.isEmpty) ? s.requiredField : null,
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: bankAccountController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: s.withdrawalAccountNumberLabel,
                      prefixIcon: const Icon(Icons.numbers),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v == null || v.isEmpty) ? s.requiredField : null,
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: bankHolderController,
                    decoration: InputDecoration(
                      labelText: s.withdrawalAccountHolderLabel,
                      prefixIcon: const Icon(Icons.person),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v == null || v.isEmpty) ? s.requiredField : null,
                  ),
                  const SizedBox(height: 20),

                  if (estimatedIdr > 0) ...[
                    Builder(
                      builder: (_) {
                        final rawCoins = int.tryParse(amountController.text) ?? 0;
                        final grossIdr = rawCoins * _exchangeRate;
                        final feeIdr = grossIdr - estimatedIdr;
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.green.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    s.tr('Gross Value', 'Nilai Bruto'),
                                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                                  ),
                                  Text(
                                    'Rp ${_formatNumber(grossIdr)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _isPro
                                        ? s.tr(
                                            'Platform Fee (Author Pro 0%)',
                                            'Potongan Platform (Author Pro 0%)',
                                          )
                                        : s.tr(
                                            'Platform Fee ($_feePercent%)',
                                            'Potongan Platform ($_feePercent%)',
                                          ),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                    ),
                                  ),
                                  Text(
                                    '- Rp ${_formatNumber(feeIdr)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: _isPro ? Colors.green : Colors.orange,
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 16),
                              Text(
                                s.tr('Net Amount Received', 'Dana Bersih Diterima'),
                                style: const TextStyle(color: Colors.grey, fontSize: 12),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Rp ${_formatNumber(estimatedIdr)}',
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: () => _submitWithdrawal(
                        ctx,
                        formKey,
                        amountController.text,
                        bankNameController.text,
                        bankAccountController.text,
                        bankHolderController.text,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        s.withdrawalSubmitAction,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      // Controller dibuat lokal untuk dialog ini. Tanpa dispose, setiap kali
      // dialog dibuka ada 4 objek teks yang tertinggal di memori.
      amountController.dispose();
      bankNameController.dispose();
      bankAccountController.dispose();
      bankHolderController.dispose();
    });
  }

  Future<void> _submitWithdrawal(
    BuildContext ctx,
    GlobalKey<FormState> formKey,
    String amount,
    String bankName,
    String bankAccount,
    String bankHolder,
  ) async {
    if (!formKey.currentState!.validate()) return;

    Navigator.pop(ctx);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final response = await ApiService.post(ApiConstants.withdrawals, body: {
        'amount_coins': int.parse(amount),
        'bank_name': bankName,
        'bank_account_number': bankAccount,
        'bank_account_name': bankHolder,
      });

      if (!mounted) return;
      Navigator.pop(context);

      if (response.success) {
        context.read<AuthProvider>().refreshProfile();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.current.tr(
                'Withdrawal request submitted!',
                'Permintaan penarikan berhasil dikirim!',
              ),
            ),
            backgroundColor: Colors.green,
          ),
        );
        _loadWithdrawals();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage(response)), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage(e)), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;
    final user = context.watch<AuthProvider>().user;
    final coins = user?['coins'] ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(s.withdrawalTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: coins >= _minWithdrawal ? _showWithdrawDialog : null,
        backgroundColor: coins >= _minWithdrawal ? Colors.green : Colors.grey,
        icon: const Icon(Icons.account_balance_wallet),
        label: Text(s.withdrawalTitle),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await context.read<AuthProvider>().refreshProfile();
                await _loadMoneyRules();
                await _loadWithdrawals();
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_loadError != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        children: [
                          Text(_loadError!, textAlign: TextAlign.center),
                          TextButton(onPressed: _loadWithdrawals, child: Text(s.retry)),
                        ],
                      ),
                    ),
                  // ── Balance Card ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.green.shade700, Colors.green.shade400],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.green.withValues(alpha: 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.withdrawalAvailableBalance,
                          style: const TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.monetization_on, color: Colors.amber, size: 36),
                            const SizedBox(width: 12),
                            Text(
                              _formatNumber(coins),
                              style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              s.tr('Coins', 'Koin'),
                              style: const TextStyle(color: Colors.white70, fontSize: 16),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            s.tr(
                              'Equivalent to Rp ${_formatNumber(_netIdr(coins))}',
                              'Setara Rp ${_formatNumber(_netIdr(coins))}',
                            ),
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AuthorProScreen(),
                        ),
                      );
                      _loadMoneyRules();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (_isPro ? Colors.green : Colors.amber)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: (_isPro ? Colors.green : Colors.amber.shade700)
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.workspace_premium_rounded,
                            color: _isPro
                                ? Colors.green.shade700
                                : Colors.amber.shade800,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _isPro
                                  ? s.tr(
                                      'Author Pro Active: 100% episode royalties and 0% withdrawal fee. Tap for plan details.',
                                      'Author Pro Aktif: Royalti episode 100% dan bebas potongan penarikan (0%). Ketuk untuk detail durasi.',
                                    )
                                  : s.tr(
                                      'Free accounts have a $_feePercent% withdrawal fee. Tap here to Upgrade to Author Pro (0% fee via QRIS himstore).',
                                      'Akun Free dikenakan potongan $_feePercent% saat tarik dana. Ketuk di sini untuk Upgrade ke Author Pro (Potongan 0% via QRIS himstore).',
                                    ),
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                fontWeight: FontWeight.w600,
                                color: theme.textTheme.bodyMedium?.color,
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 20),
                        ],
                      ),
                    ),
                  ),

                  if (coins < _minWithdrawal) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline, color: Colors.orange, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.tr(
                                'Minimum withdrawal is $_minWithdrawal Coins. You need ${_minWithdrawal - coins} more Coins.',
                                'Minimum penarikan $_minWithdrawal Coins. Kamu butuh ${_minWithdrawal - coins} Coins lagi.',
                              ),
                              style: const TextStyle(color: Colors.orange, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  Text(
                    s.withdrawalHistoryTitle,
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  if (_withdrawals.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          s.tr(
                            'No withdrawal history yet',
                            'Belum ada riwayat penarikan',
                          ),
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  else
                    ..._withdrawals.map((w) => _buildWithdrawalTile(w, s)),
                ],
              ),
            ),
    );
  }

  Widget _buildWithdrawalTile(dynamic w, AppStrings s) {
    final status = (w['status'] ?? '').toString();
    final statusColor = switch (status) {
      'completed' || 'success' => Colors.green,
      'pending' => Colors.orange,
      'processing' => Colors.blue,
      _ => Colors.red,
    };
    final statusLabel = switch (status) {
      'completed' || 'success' => s.tr('Completed', 'Selesai'),
      'pending' => s.tr('Pending', 'Menunggu'),
      'processing' => s.tr('Processing', 'Diproses'),
      'rejected' || 'failed' => s.tr('Rejected', 'Ditolak'),
      _ => status.toString(),
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${_formatNumber(w['coins'] ?? w['amount_coins'] ?? 0)} ${s.tr('Coins', 'Koin')}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(statusLabel, style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Rp ${_formatNumber(w['amount_idr'])}', style: TextStyle(color: Colors.grey[600])),
            Text('${w['bank_name']} - ${w['account_number'] ?? w['bank_account_number'] ?? ''}', style: TextStyle(color: Colors.grey[500], fontSize: 12)),
            if (w['notes'] != null && w['notes'].toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  s.tr('Note: ${w['notes']}', 'Catatan: ${w['notes']}'),
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
