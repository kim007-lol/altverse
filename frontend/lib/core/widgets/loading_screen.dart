import 'package:flutter/material.dart';

/// Layar muat standar untuk cabang `isLoading` setiap layar yang bisa di-push.
///
/// Aturan produk: setiap layar yang dibuka dari layar lain wajib punya
/// affordance kembali, termasuk selama kontennya belum selesai dimuat.
/// Tombol kembali hanya dirender saat rute memang bisa di-pop, sehingga
/// layar yang dipakai sebagai tab/root tidak menampilkan tombol nyasar.
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key, this.color, this.backgroundColor});

  final Color? color;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: CircularProgressIndicator(color: color, strokeWidth: 3),
            ),
            if (canPop)
              Positioned(
                top: 4,
                left: 4,
                child: IconButton(
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Kembali',
                  color: color,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
