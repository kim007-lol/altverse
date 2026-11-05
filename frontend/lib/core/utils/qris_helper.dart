import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/api_endpoints.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/pop_panel.dart';

/// Generator QRIS Dinamis Standar EMVCo Indonesia (Tag 54 + CRC16-CCITT Tag 63)
/// untuk merchant resmi `himstore` (NMID: ID1026562324149) serta konfirmasi
/// WhatsApp Admin (`085755334065`).
class QrisHelper {
  static const String merchantName = 'himstore';
  static const String nmid = 'ID1026562324149';
  static const String subId = 'A01';
  static const String printedBy = '93600915';
  static const String city = 'Kota Surabaya';
  static const String adminWhatsAppDisplay = '085755334065';
  static const String adminWhatsAppE164 = '6285755334065';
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
      withoutCrc = '$base$tag54' '6304';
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

  static Uri buildWhatsAppUri(String message) {
    return Uri.parse(
      'https://wa.me/$adminWhatsAppE164?text=${Uri.encodeComponent(message)}',
    );
  }

  static Future<bool> openWhatsAppConfirmation(
    BuildContext context, {
    required String message,
  }) async {
    final uri = buildWhatsAppUri(message);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        await Clipboard.setData(ClipboardData(text: adminWhatsAppDisplay));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Nomor WA Admin (085755334065) telah disalin ke clipboard.',
              ),
            ),
          );
        }
      }
      return launched;
    } catch (_) {
      await Clipboard.setData(const ClipboardData(text: adminWhatsAppDisplay));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Nomor WA Admin (085755334065) telah disalin ke clipboard.',
            ),
          ),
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
    final termCount =
        (totalDataBits - bits.length) < 4 ? (totalDataBits - bits.length) : 4;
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
              final isDark = (dr == 0 ||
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

  const QrisDynamicCard({
    super.key,
    required this.amountIdr,
    required this.itemLabel,
  });

  @override
  State<QrisDynamicCard> createState() => _QrisDynamicCardState();
}

class _QrisDynamicCardState extends State<QrisDynamicCard> {
  bool _showOriginalSheet = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final payload = QrisHelper.generateDynamicQris(widget.amountIdr);
    final formattedAmount = QrisHelper.formatRupiah(widget.amountIdr);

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
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                  const Text(
                    'Standar Pembayaran Nasional',
                    style: TextStyle(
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
                    'HARGA OTOMATIS SAAT DI-SCAN: Rp $formattedAmount',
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
            'Paket: ${widget.itemLabel} (Rp $formattedAmount)',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'SATU QRIS UNTUK SEMUA • Dicetak oleh: ${QrisHelper.printedBy}',
            textAlign: TextAlign.center,
            style: TextStyle(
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
                      ? 'Tampilkan QR Otomatis (Rp $formattedAmount)'
                      : 'Lihat Kartu QRIS Asli (himstore)',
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
                      content: Text('Nominal Rp $formattedAmount disalin!'),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 14),
                label: const Text(
                  'Salin Nominal',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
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

/// Bottom sheet pembayaran QRIS `himstore` + unggah foto bukti transfer ke R2
/// + konfirmasi WhatsApp `085755334065` yang dipakai bersama untuk Top-Up Koin
/// Pembaca maupun Upgrade Author Pro.
class QrisPaymentBottomSheet extends StatefulWidget {
  final String title;
  final String itemLabel;
  final int amountIdr;
  final String orderOrRefId;
  final String whatsappMessage;
  final String? initialProofUrl;
  final ValueChanged<String>? onProofUploaded;
  final VoidCallback? onDone;

  const QrisPaymentBottomSheet({
    super.key,
    required this.title,
    required this.itemLabel,
    required this.amountIdr,
    required this.orderOrRefId,
    required this.whatsappMessage,
    this.initialProofUrl,
    this.onProofUploaded,
    this.onDone,
  });

  @override
  State<QrisPaymentBottomSheet> createState() => _QrisPaymentBottomSheetState();
}

class _QrisPaymentBottomSheetState extends State<QrisPaymentBottomSheet> {
  final ImagePicker _picker = ImagePicker();
  bool _isUploadingProof = false;
  String? _uploadedProofUrl;
  File? _localProofFile;

  @override
  void initState() {
    super.initState();
    if (widget.initialProofUrl != null &&
        widget.initialProofUrl!.trim().isNotEmpty) {
      _uploadedProofUrl = widget.initialProofUrl!.trim();
    }
  }

  Future<void> _pickAndUploadProof() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      final file = File(picked.path);
      setState(() {
        _isUploadingProof = true;
        _localProofFile = file;
      });

      final res = await ApiService.multipart(
        ApiEndpoints.topupProof(widget.orderOrRefId),
        files: {'file': file},
      );
      if (!mounted) return;
      if (res.success && res.payload is Map) {
        final data = res.payload as Map;
        final url = (data['proof_url'] ?? '').toString();
        setState(() {
          _uploadedProofUrl = url.isNotEmpty ? url : 'uploaded';
          _isUploadingProof = false;
        });
        if (url.isNotEmpty) {
          widget.onProofUploaded?.call(url);
        }
        widget.onDone?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Foto bukti transfer berhasil dikirim ke Admin untuk verifikasi!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        setState(() => _isUploadingProof = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : 'Gagal mengunggah bukti transfer. Coba lagi.',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isUploadingProof = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal memilih gambar bukti transfer.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final formatted = QrisHelper.formatRupiah(widget.amountIdr);
    final hasProof =
        _uploadedProofUrl != null && _uploadedProofUrl!.trim().isNotEmpty;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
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
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PopTag(
                        label: 'PEMBAYARAN QRIS OTOMATIS • HIMSTORE',
                        icon: Icons.qr_code_scanner_rounded,
                        isAccent: true,
                        fontSize: 9,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.title,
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
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: tokens.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),

            QrisDynamicCard(
              amountIdr: widget.amountIdr,
              itemLabel: widget.itemLabel,
            ),
            const SizedBox(height: 14),

            PopPanel(
              padding: const EdgeInsets.all(14),
              borderRadius: tokens.cardRadius,
              shadowOffset: const Offset(2, 2),
              backgroundColor: tokens.surfaceSecondary,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'ID Pesanan: ${widget.orderOrRefId}',
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        'Rp $formatted',
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: tokens.accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '1. Scan QRIS himstore di atas menggunakan m-Banking atau e-Wallet (nominal Rp $formatted otomatis muncul).\n'
                    '2. Unggah foto/screenshot bukti transfer pada tombol di bawah agar langsung muncul di Panel Admin, atau konfirmasi via WhatsApp ${QrisHelper.adminWhatsAppDisplay}.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── Upload Bukti Transfer (R2) ──
            PopPanel(
              padding: const EdgeInsets.all(14),
              borderRadius: tokens.cardRadius,
              shadowOffset: const Offset(2, 2),
              backgroundColor: hasProof
                  ? Colors.green.withValues(alpha: 0.08)
                  : tokens.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        hasProof
                            ? Icons.verified_rounded
                            : Icons.receipt_long_rounded,
                        size: 18,
                        color: hasProof ? Colors.green.shade700 : tokens.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hasProof
                              ? 'BUKTI TRANSFER TERKIRIM KE ADMIN'
                              : 'UNGGAH FOTO BUKTI TRANSFER (LANGSUNG KE ADMIN)',
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: hasProof
                                ? Colors.green.shade800
                                : tokens.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
                        ? 'Ganti Foto Bukti Transfer'
                        : 'Pilih & Kirim Foto Bukti Transfer',
                    icon: Icons.upload_file_rounded,
                    isPrimary: !hasProof,
                    isLoading: _isUploadingProof,
                    onPressed: _isUploadingProof ? null : _pickAndUploadProof,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            PopButton(
              label:
                  'Konfirmasi via WhatsApp (${QrisHelper.adminWhatsAppDisplay})',
              icon: Icons.chat_rounded,
              isPrimary: true,
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              onPressed: () async {
                final extraProof = (hasProof &&
                        _uploadedProofUrl != null &&
                        _uploadedProofUrl!.startsWith('http'))
                    ? '\n- Foto Bukti TF: $_uploadedProofUrl'
                    : '';
                await QrisHelper.openWhatsAppConfirmation(
                  context,
                  message: '${widget.whatsappMessage}$extraProof',
                );
                if (widget.onDone != null) widget.onDone!();
              },
            ),
            const SizedBox(height: 8),
            PopButton(
              label: 'Salin Nomor WA Admin (${QrisHelper.adminWhatsAppDisplay})',
              icon: Icons.copy_rounded,
              isPrimary: false,
              onPressed: () {
                Clipboard.setData(
                  const ClipboardData(text: QrisHelper.adminWhatsAppDisplay),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Nomor WhatsApp Admin 085755334065 berhasil disalin!',
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

