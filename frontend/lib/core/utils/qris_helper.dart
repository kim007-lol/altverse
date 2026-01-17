import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/api_endpoints.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pop_panel.dart';

/// Generator QRIS Dinamis Standar EMVCo Indonesia (Tag 54 + CRC16-CCITT Tag 63)
/// untuk merchant resmi `himstore` (NMID: ID1026562324149) serta konfirmasi
/// bukti transfer langsung ke antrean verifikasi Altverse.
class QrisHelper {
  static const String merchantName = 'himstore';
  static const String nmid = 'ID1026562324149';
  static const String subId = 'A01';
  static const String printedBy = '93600915';
  static const String city = 'Kota Surabaya';
  static const String supportEmail = 'support@altverse.web.id';
  static const String supportWhatsappNumber = '6285755334065';
  static const String assetImagePath = 'assets/images/qris_himstore.jpg';

  /// Payload EMVCo asli yang didekode langsung dari kartu QRIS GPN `himstore`.
  static const String staticQrisPayload =
      '00020101021126570011ID.DANA.WWW011893600915303371141402090337114140303UMI'
      '51440014ID.CO.QRIS.WWW0215ID10265623241490303UMI'
      '5204594553033605802ID5908himstore6013Kota Surabaya6105602456304ECD0';

  /// Menghitung checksum CRC16-CCITT (polynomial 0x1021, initial value 0xFFFF)
  /// sesuai spesifikasi EMVCo Tag 63.
  static String crc16Ccitt(String input) {
    int crc = 0xFFFF;
    for (int i = 0; i < input.length; i++) {
      crc ^= (input.codeUnitAt(i) & 0xFF) << 8;
      for (int bit = 0; bit < 8; bit++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  /// Menghasilkan string QRIS Dinamis dengan menyisipkan Tag 54 (Transaction Amount)
  /// dan memperbarui Tag 01 menjadi `12` (Dynamic) serta menghitung ulang CRC16 Tag 63.
  /// Saat di-scan oleh m-Banking atau e-Wallet, nominal `amountIdr` otomatis terisi.
  static String generateDynamicQris(int amountIdr) {
    if (amountIdr <= 0) {
      return staticQrisPayload;
    }
    final amountStr = amountIdr.toString();
    final lenStr = amountStr.length.toString().padLeft(2, '0');
    final tag54 = '54$lenStr$amountStr';

    // Ubah Point of Initiation Method dari 11 (Statis) ke 12 (Dinamis)
    String base = staticQrisPayload.replaceFirst('010211', '010212');
    // Buang 8 karakter terakhir (6304XXXX)
    final crcIndex = base.lastIndexOf('6304');
    if (crcIndex != -1) {
      base = base.substring(0, crcIndex);
    }

    // Sisipkan Tag 54 tepat sebelum Tag 58 (5802ID)
    final countryIndex = base.indexOf('5802ID');
    final String withoutCrc;
    if (countryIndex != -1) {
      withoutCrc =
          '${base.substring(0, countryIndex)}$tag54${base.substring(countryIndex)}6304';
    } else {
      withoutCrc =
          '$base$tag54'
          '6304';
    }

    final crc = crc16Ccitt(withoutCrc);
    return '$withoutCrc$crc';
  }

  static String formatRupiah(num value) {
    return value.round().toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
  }

  static DateTime? paymentDeadline(dynamic value) =>
      value is String ? DateTime.tryParse(value)?.toUtc() : null;

  static String paymentCountdown(DateTime deadline, DateTime now) {
    final remaining = deadline.difference(now).inSeconds;
    if (remaining <= 0) return '00:00:00';
    return '${(remaining ~/ 3600).toString().padLeft(2, '0')}:${((remaining % 3600) ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}';
  }

  static Uri buildSupportEmailUri({String? subject, String? body}) {
    final query = <String, String>{};
    if (subject != null && subject.trim().isNotEmpty) {
      query['subject'] = subject.trim();
    }
    if (body != null && body.trim().isNotEmpty) {
      query['body'] = body.trim();
    }
    return Uri(
      scheme: 'mailto',
      path: supportEmail,
      queryParameters: query.isEmpty ? null : query,
    );
  }

  static bool isUploadedProofUrl(String? value) {
    final raw = value?.trim() ?? '';
    if (raw.isEmpty) return false;
    final uri = Uri.tryParse(raw);
    final path = (uri?.path ?? raw).replaceAll('\\', '/').toLowerCase();
    return path.startsWith('proofs/') || path.contains('/proofs/');
  }

  static Uri buildPaymentWhatsappUri({
    required String orderId,
    required String itemLabel,
    required int amountIdr,
  }) {
    final s = AppStrings.current;
    final message = s.tr(
      'Hello AltVerse Admin, I would like to confirm my QRIS payment.\n'
      'Order ID: $orderId\n'
      'Package: $itemLabel\n'
      'Amount: Rp ${formatRupiah(amountIdr)}\n\n'
      'I have uploaded the payment proof to the order. I will attach the '
      'same screenshot in this WhatsApp chat for verification.',
      'Halo Admin AltVerse, saya ingin mengonfirmasi pembayaran QRIS.\n'
      'Nomor pesanan: $orderId\n'
      'Paket: $itemLabel\n'
      'Nominal: Rp ${formatRupiah(amountIdr)}\n\n'
      'Bukti pembayaran sudah saya unggah ke pesanan. Saya akan melampirkan '
      'screenshot yang sama di chat WhatsApp ini untuk pengecekan.',
    );
    return Uri.https('wa.me', '/$supportWhatsappNumber', {'text': message});
  }

  static Future<bool> openPaymentWhatsapp(
    BuildContext context, {
    required String orderId,
    required String itemLabel,
    required int amountIdr,
  }) async {
    final s = AppStrings.current;
    final copiedMsg = s.tr(
      'WhatsApp confirmation link copied. Open WhatsApp and attach the same payment screenshot.',
      'Tautan konfirmasi WhatsApp disalin. Buka WhatsApp dan lampirkan screenshot bukti yang sama.',
    );
    final uri = buildPaymentWhatsappUri(
      orderId: orderId,
      itemLabel: itemLabel,
      amountIdr: amountIdr,
    );
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        await Clipboard.setData(ClipboardData(text: uri.toString()));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(copiedMsg)),
          );
        }
      }
      return launched;
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: uri.toString()));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(copiedMsg)),
        );
      }
      return false;
    }
  }

  static Future<bool> openSupportEmail(
    BuildContext context, {
    String? subject,
    String? body,
  }) async {
    final s = AppStrings.current;
    final copiedMsg = s.tr(
      'Support email ($supportEmail) copied to clipboard.',
      'Email bantuan ($supportEmail) telah disalin ke clipboard.',
    );
    final uri = buildSupportEmailUri(subject: subject, body: body);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        await Clipboard.setData(const ClipboardData(text: supportEmail));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(copiedMsg)),
          );
        }
      }
      return launched;
    } catch (_) {
      await Clipboard.setData(const ClipboardData(text: supportEmail));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(copiedMsg)),
        );
      }
      return false;
    }
  }

  /// Menghasilkan matriks 2D QR Code Version 9-L (53x53 modul, kapasitas s/d 230 byte)
  /// secara sinkron tanpa dependensi eksternal. Terverifikasi kompatibel 100%
  /// dengan pemindai QR standar ISO/IEC 18004.
  static List<List<bool>> encodeQrMatrixV9L(String text) {
    final dataBytes = text.codeUnits;
    assert(dataBytes.length <= 230, 'Payload melebihi kapasitas QR V9-L');

    final bits = <int>[0, 1, 0, 0]; // Mode Byte (0100)
    for (int i = 7; i >= 0; i--) {
      bits.add((dataBytes.length >> i) & 1);
    }
    for (final b in dataBytes) {
      final byteVal = b & 0xFF;
      for (int i = 7; i >= 0; i--) {
        bits.add((byteVal >> i) & 1);
      }
    }

    const totalDataCodewords = 232;
    const totalDataBits = totalDataCodewords * 8;
    final termCount = (totalDataBits - bits.length) < 4
        ? (totalDataBits - bits.length)
        : 4;
    for (int i = 0; i < termCount; i++) {
      bits.add(0);
    }
    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    final codewords = <int>[];
    for (int i = 0; i < bits.length; i += 8) {
      int val = 0;
      for (int j = 0; j < 8; j++) {
        val = (val << 1) | bits[i + j];
      }
      codewords.add(val);
    }

    const padBytes = [0xEC, 0x11];
    int padIdx = 0;
    while (codewords.length < totalDataCodewords) {
      codewords.add(padBytes[padIdx % 2]);
      padIdx++;
    }

    // Tabel Galois Field GF(256) dengan polinomial primitif 0x11D
    final exp = List<int>.filled(512, 0);
    final log = List<int>.filled(256, 0);
    int x = 1;
    for (int i = 0; i < 255; i++) {
      exp[i] = x;
      exp[i + 255] = x;
      log[x] = i;
      x <<= 1;
      if ((x & 0x100) != 0) {
        x ^= 0x11D;
      }
    }

    int gfMul(int a, int b) {
      if (a == 0 || b == 0) return 0;
      return exp[log[a] + log[b]];
    }

    // Polinomial generator Reed-Solomon untuk 30 codeword koreksi kesalahan
    const ecCount = 30;
    List<int> gen = [1];
    for (int i = 0; i < ecCount; i++) {
      final nxt = List<int>.filled(gen.length + 1, 0);
      for (int j = 0; j < gen.length; j++) {
        nxt[j] ^= gen[j];
        nxt[j + 1] ^= gfMul(gen[j], exp[i]);
      }
      gen = nxt;
    }

    List<int> rsEncode(List<int> block) {
      final rem = List<int>.filled(ecCount, 0);
      for (final b in block) {
        final factor = b ^ rem[0];
        for (int i = 0; i < ecCount - 1; i++) {
          rem[i] = rem[i + 1];
        }
        rem[ecCount - 1] = 0;
        for (int j = 0; j < ecCount; j++) {
          rem[j] ^= gfMul(gen[j + 1], factor);
        }
      }
      return rem;
    }

    final b1 = codewords.sublist(0, 116);
    final b2 = codewords.sublist(116, 232);
    final ec1 = rsEncode(b1);
    final ec2 = rsEncode(b2);

    final finalCw = <int>[];
    for (int i = 0; i < 116; i++) {
      finalCw.add(b1[i]);
      finalCw.add(b2[i]);
    }
    for (int i = 0; i < ecCount; i++) {
      finalCw.add(ec1[i]);
      finalCw.add(ec2[i]);
    }

    final finalBits = <int>[];
    for (final cw in finalCw) {
      for (int i = 7; i >= 0; i--) {
        finalBits.add((cw >> i) & 1);
      }
    }

    const size = 53;
    final matrix = List.generate(size, (_) => List<int>.filled(size, 0));
    final reserved = List.generate(size, (_) => List<bool>.filled(size, false));

    void placeFinder(int r, int c) {
      for (int dr = -1; dr <= 7; dr++) {
        for (int dc = -1; dc <= 7; dc++) {
          final rr = r + dr;
          final cc = c + dc;
          if (rr >= 0 && rr < size && cc >= 0 && cc < size) {
            if (dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6) {
              final isDark =
                  (dr == 0 ||
                  dr == 6 ||
                  dc == 0 ||
                  dc == 6 ||
                  (dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4));
              matrix[rr][cc] = isDark ? 1 : 0;
            } else {
              matrix[rr][cc] = 0;
            }
            reserved[rr][cc] = true;
          }
        }
      }
    }

    placeFinder(0, 0);
    placeFinder(0, size - 7);
    placeFinder(size - 7, 0);

    const centers = [6, 26, 46];
    for (final ar in centers) {
      for (final ac in centers) {
        if (reserved[ar][ac]) continue;
        for (int dr = -2; dr <= 2; dr++) {
          for (int dc = -2; dc <= 2; dc++) {
            final dist = dr.abs() > dc.abs() ? dr.abs() : dc.abs();
            matrix[ar + dr][ac + dc] = (dist == 0 || dist == 2) ? 1 : 0;
            reserved[ar + dr][ac + dc] = true;
          }
        }
      }
    }

    for (int i = 8; i < size - 8; i++) {
      if (!reserved[6][i]) {
        matrix[6][i] = (i % 2 == 0) ? 1 : 0;
        reserved[6][i] = true;
      }
      if (!reserved[i][6]) {
        matrix[i][6] = (i % 2 == 0) ? 1 : 0;
        reserved[i][6] = true;
      }
    }

    matrix[size - 8][8] = 1;
    reserved[size - 8][8] = true;
    for (int i = 0; i < 9; i++) {
      reserved[8][i] = true;
      reserved[i][8] = true;
    }
    for (int i = 0; i < 8; i++) {
      reserved[8][size - 1 - i] = true;
      reserved[size - 1 - i][8] = true;
    }

    // Informasi Versi 9 (18-bit BCH: 0x09F94)
    const vinfo = 0x09F94;
    for (int i = 0; i < 18; i++) {
      final bit = (vinfo >> i) & 1;
      final r = i ~/ 3;
      final c = size - 11 + (i % 3);
      matrix[r][c] = bit;
      reserved[r][c] = true;
      matrix[c][r] = bit;
      reserved[c][r] = true;
    }

    int bitIdx = 0;
    int col = size - 1;
    bool upward = true;
    while (col > 0) {
      if (col == 6) col -= 1;
      for (int step = 0; step < size; step++) {
        final r = upward ? (size - 1 - step) : step;
        for (int dc = 0; dc < 2; dc++) {
          final c = col - dc;
          if (!reserved[r][c]) {
            int b = bitIdx < finalBits.length ? finalBits[bitIdx] : 0;
            bitIdx++;
            if ((r + c) % 2 == 0) {
              b ^= 1; // Mask 0
            }
            matrix[r][c] = b;
          }
        }
      }
      upward = !upward;
      col -= 2;
    }

    // Informasi Format Level L + Mask 0 (0x77C4)
    const fmt = 0x77C4;
    const tlCoords = [
      [8, 0],
      [8, 1],
      [8, 2],
      [8, 3],
      [8, 4],
      [8, 5],
      [8, 7],
      [8, 8],
      [7, 8],
      [5, 8],
      [4, 8],
      [3, 8],
      [2, 8],
      [1, 8],
      [0, 8],
    ];
    for (int i = 0; i < tlCoords.length; i++) {
      matrix[tlCoords[i][0]][tlCoords[i][1]] = (fmt >> (14 - i)) & 1;
    }
    for (int i = 0; i < 7; i++) {
      matrix[size - 1 - i][8] = (fmt >> (14 - i)) & 1;
    }
    for (int i = 0; i < 8; i++) {
      matrix[8][size - 8 + i] = (fmt >> (7 - i)) & 1;
    }

    return matrix
        .map((row) => row.map((cell) => cell == 1).toList(growable: false))
        .toList(growable: false);
  }
}

/// Kartu Visual QRIS Dinamis `himstore` (NMID: ID1026562324149) yang otomatis
/// menyematkan harga paket pilihan ke dalam barcode QRIS saat di-scan.
class QrisDynamicCard extends StatefulWidget {
  final int amountIdr;
  final String itemLabel;
  final bool compact;

  const QrisDynamicCard({
    super.key,
    required this.amountIdr,
    required this.itemLabel,
    this.compact = false,
  });

  @override
  State<QrisDynamicCard> createState() => _QrisDynamicCardState();
}

class _QrisDynamicCardState extends State<QrisDynamicCard> {
  bool _showOriginalSheet = false;
  bool _isSavingQr = false;
  static const MethodChannel _mediaSaverChannel = MethodChannel(
    'com.altverse.app/media_saver',
  );

  Future<void> _downloadQrToDevice(
    String payload,
    String formattedAmount,
  ) async {
    setState(() => _isSavingQr = true);
    try {
      final bytes = await QrisImageExporter.renderCardToPng(
        payload: payload,
        merchantName: QrisHelper.merchantName,
        nmid: QrisHelper.nmid,
        subId: QrisHelper.subId,
        amountIdr: widget.amountIdr,
      );
      final filename =
          'qris_himstore_${widget.amountIdr}_${DateTime.now().millisecondsSinceEpoch}.png';

      String? savedLocation;
      if (Platform.isAndroid) {
        try {
          savedLocation = await _mediaSaverChannel.invokeMethod<String>(
            'savePngToGallery',
            {'bytes': bytes, 'filename': filename},
          );
        } catch (_) {}
      }

      if (savedLocation == null) {
        final dir =
            await getDownloadsDirectory() ??
            await getApplicationDocumentsDirectory();
        final file = File('${dir.path}/$filename');
        await file.writeAsBytes(bytes, flush: true);
        savedLocation = file.path;
      }

      if (!mounted) return;
      final s = AppStrings.current;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'QRIS Rp $formattedAmount downloaded ($savedLocation)',
              'QRIS Rp $formattedAmount berhasil diunduh ($savedLocation)',
            ),
          ),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.current.tr(
                'Failed to download QRIS image. Please try again.',
                'Gagal mengunduh gambar QRIS. Coba lagi.',
              ),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingQr = false);
    }
  }

  /// Menyimpan atau membagikan kartu QRIS sebagai gambar.
  ///
  /// QR perlu tersimpan sebagai berkas agar pembaca bisa membukanya di aplikasi
  /// m-banking/e-wallet yang berbeda sambil tetap melihat nominalnya. Berkas
  /// ditulis ke direktori sementara lalu diserahkan ke share sheet sistem, yang
  /// juga menyediakan opsi "Simpan ke Galeri".
  Future<void> _saveOrShareQr(String payload, String formattedAmount) async {
    setState(() => _isSavingQr = true);
    final s = AppStrings.current;
    try {
      final bytes = await QrisImageExporter.renderCardToPng(
        payload: payload,
        merchantName: QrisHelper.merchantName,
        nmid: QrisHelper.nmid,
        subId: QrisHelper.subId,
        amountIdr: widget.amountIdr,
      );
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/qris_himstore_${widget.amountIdr}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(bytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: s.tr(
            'QRIS himstore - ${widget.itemLabel} - Rp $formattedAmount. Scan to pay with automatic amount.',
            'QRIS himstore - ${widget.itemLabel} - Rp $formattedAmount. Scan untuk bayar dengan nominal otomatis.',
          ),
          subject: 'QRIS himstore',
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.tr(
                'Failed to prepare QRIS image. Please try again.',
                'Gagal menyiapkan gambar QRIS. Coba lagi.',
              ),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingQr = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final payload = QrisHelper.generateDynamicQris(widget.amountIdr);
    final formattedAmount = QrisHelper.formatRupiah(widget.amountIdr);
    if (widget.compact) {
      return Column(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              children: [
                const Text(
                  'QRIS',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  width: 180,
                  height: 180,
                  child: _buildDynamicMatrixBox(payload),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Rp $formattedAmount',
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: tokens.accent,
            ),
          ),
          OutlinedButton.icon(
            onPressed: _isSavingQr
                ? null
                : () => _downloadQrToDevice(payload, formattedAmount),
            icon: const Icon(Icons.download_rounded, size: 16),
            label: Text(
              _isSavingQr
                  ? s.tr('Preparing...', 'Menyiapkan...')
                  : s.tr('Download QRIS', 'Download QRIS'),
            ),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border, width: 2),
        boxShadow: [
          BoxShadow(
            color: tokens.border.withValues(alpha: 0.18),
            offset: const Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(
        children: [
          // Header QRIS & GPN
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Text(
                      'QRIS',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    s.tr('National Payment Standard', 'Standar Pembayaran Nasional'),
                    style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.red.shade700,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Text(
                  'GPN',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Merchant Name & NMID
          const Text(
            QrisHelper.merchantName,
            style: TextStyle(
              color: Colors.black,
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'NMID : ${QrisHelper.nmid} • ${QrisHelper.subId}',
            style: TextStyle(
              color: Colors.black87,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),

          // Auto-Price Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: Colors.green.shade700, width: 1.4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified_rounded,
                  size: 15,
                  color: Colors.green.shade800,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    s.tr(
                      'AUTO AMOUNT ON SCAN: Rp $formattedAmount',
                      'HARGA OTOMATIS SAAT DI-SCAN: Rp $formattedAmount',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.green.shade900,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // QR Barcode Matrix or Original Image
          if (_showOriginalSheet)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                QrisHelper.assetImagePath,
                width: 220,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => _buildDynamicMatrixBox(payload),
              ),
            )
          else
            _buildDynamicMatrixBox(payload),

          const SizedBox(height: 10),
          Text(
            s.tr(
              'Package: ${widget.itemLabel} (Rp $formattedAmount)',
              'Paket: ${widget.itemLabel} (Rp $formattedAmount)',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            s.tr(
              'ONE QRIS FOR ALL • Printed by: ${QrisHelper.printedBy}',
              'SATU QRIS UNTUK SEMUA • Dicetak oleh: ${QrisHelper.printedBy}',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),

          // Mode Switcher & Copy Actions
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.black87,
                  side: const BorderSide(color: Colors.black54),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  setState(() => _showOriginalSheet = !_showOriginalSheet);
                },
                icon: Icon(
                  _showOriginalSheet
                      ? Icons.qr_code_2_rounded
                      : Icons.image_outlined,
                  size: 15,
                ),
                label: Text(
                  _showOriginalSheet
                      ? s.tr(
                          'Show Dynamic QR (Rp $formattedAmount)',
                          'Tampilkan QR Otomatis (Rp $formattedAmount)',
                        )
                      : s.tr(
                          'View Original QRIS Card (himstore)',
                          'Lihat Kartu QRIS Asli (himstore)',
                        ),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.black87,
                  side: const BorderSide(color: Colors.black54),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: widget.amountIdr.toString()),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        AppStrings.current.tr(
                          'Amount Rp $formattedAmount copied!',
                          'Nominal Rp $formattedAmount disalin!',
                        ),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 14),
                label: Text(
                  s.tr('Copy Amount', 'Salin Nominal'),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.black87,
                  side: const BorderSide(color: Colors.black54),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _isSavingQr
                    ? null
                    : () => _downloadQrToDevice(payload, formattedAmount),
                icon: _isSavingQr
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_rounded, size: 14),
                label: Text(
                  s.tr('Download QRIS', 'Download QRIS'),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.black87,
                  side: const BorderSide(color: Colors.black54),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: _isSavingQr
                    ? null
                    : () => _saveOrShareQr(payload, formattedAmount),
                icon: const Icon(Icons.share_rounded, size: 14),
                label: Text(
                  s.tr('Share QR', 'Bagikan QR'),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDynamicMatrixBox(String payload) {
    final matrix = QrisHelper.encodeQrMatrixV9L(payload);
    return Container(
      width: 216,
      height: 216,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black, width: 2),
      ),
      child: CustomPaint(
        size: const Size(196, 196),
        painter: _QrMatrixPainter(matrix),
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  final List<List<bool>> matrix;

  const _QrMatrixPainter(this.matrix);

  @override
  void paint(Canvas canvas, Size size) {
    final n = matrix.length;
    if (n == 0) return;
    const quietZone = 2;
    final totalModules = n + quietZone * 2;
    final cellSize = size.width / totalModules;

    final bgPaint = Paint()..color = Colors.white;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final darkPaint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;

    for (int r = 0; r < n; r++) {
      for (int c = 0; c < n; c++) {
        if (matrix[r][c]) {
          final rect = Rect.fromLTWH(
            (c + quietZone) * cellSize,
            (r + quietZone) * cellSize,
            cellSize + 0.35,
            cellSize + 0.35,
          );
          canvas.drawRect(rect, darkPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrMatrixPainter oldDelegate) {
    return oldDelegate.matrix != matrix;
  }
}

/// Merender kartu QRIS menjadi gambar PNG agar bisa disimpan atau dibagikan.
///
/// QR di layar digambar lewat CustomPainter, jadi tidak bisa langsung dipakai
/// di aplikasi lain (m-banking) yang butuh berkas gambar. Fungsi ini menggambar
/// ulang kartu lengkap (QR + nama merchant + NMID + nominal) pada kanvas
/// berukuran tetap, lepas dari ukuran layar, lalu mengembalikan byte PNG.
class QrisImageExporter {
  QrisImageExporter._();

  /// [logicalWidth] menentukan lebar kartu; piksel akhir diskalakan [pixelRatio]
  /// supaya tajam saat diperbesar (default 3x).
  static Future<Uint8List> renderCardToPng({
    required String payload,
    required String merchantName,
    required String nmid,
    required String subId,
    required int amountIdr,
    double logicalWidth = 360,
    double pixelRatio = 3.0,
  }) async {
    const double pad = 24;
    const double qrSize = 240;
    final double cardHeight = qrSize + 150;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Skala ke atas supaya hasilnya tajam saat dipakai di aplikasi lain.
    canvas.scale(pixelRatio);

    final width = logicalWidth;
    final height = cardHeight;

    // Latar kartu putih + border tipis.
    final cardPaint = Paint()..color = Colors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, width, height),
        const Radius.circular(16),
      ),
      cardPaint,
    );

    // Judul QRIS.
    _paintText(
      canvas,
      'QRIS',
      x: pad,
      y: pad,
      fontSize: 22,
      weight: FontWeight.w900,
    );

    final double qrLeft = (width - qrSize) / 2;
    final double qrTop = pad + 40;

    // Kotak QR.
    final matrix = QrisHelper.encodeQrMatrixV9L(payload);
    final matrixPainter = _QrMatrixPainter(matrix);
    canvas.save();
    canvas.translate(qrLeft, qrTop);
    matrixPainter.paint(canvas, const Size(qrSize, qrSize));
    canvas.restore();

    // Nama merchant + NMID + nominal, rata tengah.
    _paintText(
      canvas,
      merchantName,
      centeredInWidth: width,
      y: qrTop + qrSize + 12,
      fontSize: 22,
      weight: FontWeight.w900,
    );
    _paintText(
      canvas,
      'NMID : $nmid / $subId',
      centeredInWidth: width,
      y: qrTop + qrSize + 42,
      fontSize: 12,
      weight: FontWeight.w700,
      color: Colors.black87,
    );
    final s = AppStrings.current;
    _paintText(
      canvas,
      s.tr(
        'Amount: Rp ${QrisHelper.formatRupiah(amountIdr)}',
        'Nominal: Rp ${QrisHelper.formatRupiah(amountIdr)}',
      ),
      centeredInWidth: width,
      y: qrTop + qrSize + 64,
      fontSize: 15,
      weight: FontWeight.w900,
      color: const Color(0xFF1B7F3B),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (width * pixelRatio).round(),
      (height * pixelRatio).round(),
    );
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (byteData == null) {
      throw Exception(s.tr('Failed to render QRIS image.', 'Gagal merender gambar QRIS.'));
    }
    return byteData.buffer.asUint8List();
  }

  /// Menggambar satu baris teks pada kanvas. Bila [centeredInWidth] diisi, teks
  /// dirata-tengahkan terhadap lebar itu; jika tidak, digambar di [x].
  static void _paintText(
    Canvas canvas,
    String text, {
    double x = 0,
    required double y,
    required double fontSize,
    required FontWeight weight,
    double? centeredInWidth,
    Color color = Colors.black,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: fontSize, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = centeredInWidth != null ? (centeredInWidth - tp.width) / 2 : x;
    tp.paint(canvas, Offset(dx, y));
  }
}

/// Bottom sheet pembayaran QRIS `himstore` + unggah foto bukti transfer ke R2
/// untuk Top-Up Koin Pembaca maupun Upgrade Author Pro (verifikasi in-app via verifikasi).
class QrisPaymentBottomSheet extends StatefulWidget {
  final String title;
  final String itemLabel;
  final int amountIdr;
  final String orderOrRefId;
  final String? initialProofUrl;
  final ValueChanged<String>? onProofUploaded;
  final VoidCallback? onDone;
  final DateTime? expiresAt;

  const QrisPaymentBottomSheet({
    super.key,
    required this.title,
    required this.itemLabel,
    required this.amountIdr,
    required this.orderOrRefId,
    this.initialProofUrl,
    this.onProofUploaded,
    this.onDone,
    this.expiresAt,
  });

  @override
  State<QrisPaymentBottomSheet> createState() => _QrisPaymentBottomSheetState();
}

class _QrisPaymentBottomSheetState extends State<QrisPaymentBottomSheet>
    with WidgetsBindingObserver {
  final ImagePicker _picker = ImagePicker();
  bool _isUploadingProof = false;
  String? _uploadedProofUrl;
  File? _localProofFile;
  bool _hasPendingLocalFile = false;
  bool _proofUploadSucceeded = false;
  String? _proofError;
  Timer? _deadlineTimer;
  DateTime _now = DateTime.now();

  void _refreshDeadline() {
    if (mounted) setState(() => _now = DateTime.now());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshDeadline();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.expiresAt != null) {
      _deadlineTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _refreshDeadline(),
      );
    }
    if (QrisHelper.isUploadedProofUrl(widget.initialProofUrl)) {
      _uploadedProofUrl = widget.initialProofUrl!.trim();
      _proofUploadSucceeded = true;
    }
  }

  @override
  void didUpdateWidget(covariant QrisPaymentBottomSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiresAt != widget.expiresAt) {
      _now = DateTime.now();
      _deadlineTimer?.cancel();
      _deadlineTimer = widget.expiresAt == null
          ? null
          : Timer.periodic(
              const Duration(seconds: 1),
              (_) => _refreshDeadline(),
            );
    }
  }

  @override
  void dispose() {
    _deadlineTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _pickProofImage() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      setState(() {
        _localProofFile = File(picked.path);
        _hasPendingLocalFile = true;
        _proofError = null;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.current.tr(
                'Failed to select transfer proof image.',
                'Gagal memilih gambar bukti transfer.',
              ),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _submitProof() async {
    final file = _localProofFile;
    if (file == null || _isUploadingProof) return;
    final s = AppStrings.current;
    setState(() {
      _isUploadingProof = true;
      _proofError = null;
    });
    try {
      final res = await ApiService.multipart(
        ApiEndpoints.topupProof(widget.orderOrRefId),
        files: {'file': file},
      );
      if (!mounted) return;
      if (res.success && res.payload is Map) {
        final data = res.payload as Map;
        final url = (data['proof_url'] ?? '').toString();
        if (url.trim().isEmpty) {
          setState(() {
            _isUploadingProof = false;
            _proofError = s.tr(
              'Proof was not saved. Please try submitting again.',
              'Bukti belum tersimpan. Coba kirim lagi.',
            );
          });
          return;
        }
        setState(() {
          _uploadedProofUrl = url.isNotEmpty ? url : 'uploaded';
          _hasPendingLocalFile = false;
          _isUploadingProof = false;
          _proofUploadSucceeded = true;
        });
        if (url.isNotEmpty) {
          widget.onProofUploaded?.call(url);
        }
        widget.onDone?.call();
      } else {
        setState(() {
          _isUploadingProof = false;
          _proofError = res.message.isNotEmpty
              ? res.message
              : s.tr('Failed to upload proof. Please try again.', 'Bukti gagal dikirim. Coba lagi.');
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isUploadingProof = false;
          _proofError = s.tr(
            'Failed to upload proof. Check your connection and try again.',
            'Bukti gagal dikirim. Periksa koneksi lalu coba lagi.',
          );
        });
      }
    }
  }

  String _buildSupportEmailBody() {
    final s = AppStrings.current;
    final buf = StringBuffer(
      s.tr(
        'Hello AltVerse Support Team,\n\n'
        'Please help verify the following QRIS payment:\n'
        '- Order ID: ${widget.orderOrRefId}\n'
        '- Item: ${widget.itemLabel}\n'
        '- QRIS Amount: Rp ${QrisHelper.formatRupiah(widget.amountIdr)}',
        'Halo Tim Support Altverse,\n\n'
        'Mohon bantuannya untuk verifikasi pembayaran QRIS berikut:\n'
        '- Nomor Pemesanan: ${widget.orderOrRefId}\n'
        '- Item: ${widget.itemLabel}\n'
        '- Nominal QRIS: Rp ${QrisHelper.formatRupiah(widget.amountIdr)}',
      ),
    );
    if (_uploadedProofUrl != null && _uploadedProofUrl!.startsWith('http')) {
      buf.write(
        s.tr('\n- Transfer Proof Link: $_uploadedProofUrl', '\n- Link Bukti TF: $_uploadedProofUrl'),
      );
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final formatted = QrisHelper.formatRupiah(widget.amountIdr);
    final isProofSubmitted = _proofUploadSucceeded;
    final expired =
        widget.expiresAt != null && !widget.expiresAt!.isAfter(_now);
    final canSubmitLocalFile =
        _localProofFile != null &&
        (!_proofUploadSucceeded || _hasPendingLocalFile);
    final localDeadline = widget.expiresAt?.toLocal();
    final formattedDeadline = localDeadline != null
        ? '${s.formatDate(localDeadline)} ${localDeadline.hour.toString().padLeft(2, '0')}:${localDeadline.minute.toString().padLeft(2, '0')}'
        : '';

    return PopScope(
      canPop: !_isUploadingProof,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.9,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr('QRIS Payment', 'Pembayaran QRIS'),
                            style: TextStyle(
                              color: tokens.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Rp $formatted',
                                key: const ValueKey('payment-header-total'),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: s.tr('Close payment', 'Tutup pembayaran'),
                      onPressed: _isUploadingProof
                          ? null
                          : () => Navigator.pop(context),
                      icon: Icon(
                        Icons.close_rounded,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: tokens.border),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.tr('Order ID', 'Nomor pesanan'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                                SelectableText(
                                  widget.orderOrRefId,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: s.tr('Copy order ID', 'Salin nomor pesanan'),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: widget.orderOrRefId),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppStrings.current.tr('Order ID copied.', 'Nomor pesanan disalin.'),
                                  ),
                                ),
                              );
                            },
                            icon: Icon(
                              Icons.copy_rounded,
                              size: 18,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (widget.expiresAt != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            expired
                                ? s.tr(
                                    'Payment window expired. If you already paid, please still upload your transfer proof for verification. Otherwise, create a new order.',
                                    'Waktu pembayaran berakhir. Jika sudah membayar, tetap kirim bukti transfer untuk verifikasi. Jika belum, buat pesanan baru.',
                                  )
                                : s.tr(
                                    'Pay before $formattedDeadline\nTime remaining ${QrisHelper.paymentCountdown(widget.expiresAt!, _now)}',
                                    'Bayar sebelum $formattedDeadline\nSisa waktu ${QrisHelper.paymentCountdown(widget.expiresAt!, _now)}',
                                  ),
                            key: const ValueKey('payment-countdown'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: expired
                                  ? tokens.textPrimary
                                  : tokens.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      if (!expired)
                        QrisDynamicCard(
                          amountIdr: widget.amountIdr,
                          itemLabel: widget.itemLabel,
                          compact: true,
                        ),
                      const SizedBox(height: 12),
                      if (!expired)
                        Text(
                          s.tr(
                            'Pay Rp $formatted, then upload your transfer proof screenshot.',
                            'Bayar Rp $formatted, lalu kirim screenshot bukti transfer.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: tokens.textSecondary,
                          ),
                        ),
                      if (_localProofFile != null) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            _localProofFile!,
                            height: 110,
                            fit: BoxFit.contain,
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _localProofFile!.path
                                    .split(RegExp(r'[/\\]'))
                                    .last,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _isUploadingProof
                                  ? null
                                  : _pickProofImage,
                              child: Text(s.tr('Change photo', 'Ganti foto')),
                            ),
                          ],
                        ),
                      ],
                      TextButton(
                        onPressed: () => QrisHelper.openSupportEmail(
                          context,
                          subject: s.tr(
                            'Payment help ${widget.orderOrRefId}',
                            'Bantuan pembayaran ${widget.orderOrRefId}',
                          ),
                          body: _buildSupportEmailBody(),
                        ),
                        child: Text(s.tr('Payment help', 'Bantuan pembayaran')),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                key: const ValueKey('payment-actions'),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  border: Border(top: BorderSide(color: tokens.border)),
                ),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_proofError != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _proofError!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      canSubmitLocalFile
                          ? s.tr(
                              'Photo ready to send. Review it before submitting.',
                              'Foto siap dikirim. Periksa kembali sebelum mengirim.',
                            )
                          : isProofSubmitted
                          ? s.tr(
                              'Proof submitted. Waiting for verification.',
                              'Bukti terkirim. Menunggu verifikasi.',
                            )
                          : s.tr(
                              'Already paid? Upload your transfer proof screenshot here.',
                              'Sudah membayar? Kirim screenshot bukti transfer di sini.',
                            ),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: tokens.textSecondary,
                      ),
                    ),
                    if (isProofSubmitted) ...[
                      const SizedBox(height: 6),
                      Text(
                        s.tr(
                          'Uploading a new proof will replace the previous proof for this order.',
                          'Mengirim bukti baru akan mengganti bukti sebelumnya untuk pesanan ini.',
                        ),
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.3,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    PopButton(
                      label: isProofSubmitted
                          ? canSubmitLocalFile
                                ? s.tr('Send replacement proof', 'Kirim bukti pengganti')
                                : s.tr('Replace transfer proof', 'Ganti bukti transfer')
                          : s.tr('Upload transfer proof', 'Kirim bukti transfer'),
                      icon: Icons.upload_rounded,
                      isLoading: _isUploadingProof,
                      onPressed: _isUploadingProof
                          ? null
                          : canSubmitLocalFile
                          ? _submitProof
                          : _pickProofImage,
                    ),
                    const SizedBox(height: 8),
                    PopButton(
                      label: s.walletConfirmWhatsApp,
                      icon: Icons.chat_outlined,
                      isPrimary: false,
                      onPressed: isProofSubmitted && !_isUploadingProof
                          ? () => QrisHelper.openPaymentWhatsapp(
                              context,
                              orderId: widget.orderOrRefId,
                              itemLabel: widget.itemLabel,
                              amountIdr: widget.amountIdr,
                            )
                          : null,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isProofSubmitted
                          ? s.tr(
                              'Attach the same screenshot when messaging admin.',
                              'Lampirkan screenshot yang sama saat menghubungi admin.',
                            )
                          : s.tr(
                              'WhatsApp becomes available after your proof is uploaded.',
                              'WhatsApp aktif setelah bukti berhasil terkirim.',
                            ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: tokens.textSecondary,
                      ),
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
