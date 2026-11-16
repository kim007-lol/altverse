import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

/// Pengendali musik latar yang hidup selama layar baca terbuka.
///
/// Sebelumnya AudioPlayer dimiliki MusicPlayerWidget, yang berada di dalam
/// toolbar. Toolbar di-unmount saat mode baca penuh, sehingga widgetnya ikut
/// di-dispose dan musik berhenti. Pemilik audio harus hidup lebih lama dari
/// toolbar, jadi player dipindah ke ReadingScreen dan widget hanya menampilkan
/// kontrolnya.
class BackgroundMusicController {
  BackgroundMusicController();

  AudioPlayer? _player;
  StreamSubscription<ProcessingState>? _stateSub;
  String _loadedUrl = '';
  bool _muted = false;
  bool _hasError = false;

  final ValueNotifier<bool> muted = ValueNotifier<bool>(false);
  final ValueNotifier<bool> hasError = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isLoading = ValueNotifier<bool>(false);

  /// Memuat dan memutar musik dari [url]. Aman dipanggil berulang: URL yang
  /// sama tidak memuat ulang, sehingga membuka/menutup toolbar tidak
  /// menghentikan atau me-restart lagu.
  Future<void> load(String url) async {
    if (url.isEmpty || url == _loadedUrl) return;
    _loadedUrl = url;
    isLoading.value = true;
    hasError.value = false;
    _hasError = false;

    try {
      final player = _player ??= AudioPlayer();
      // Batalkan langganan lama supaya tidak menumpuk saat lagu berganti.
      await _stateSub?.cancel();
      await player.setAudioSource(AudioSource.uri(Uri.parse(url)));
      await player.setVolume(_muted ? 0.0 : 0.5);
      await player.setLoopMode(LoopMode.one);
      isLoading.value = false;

      unawaited(player.play());

      _stateSub = player.processingStateStream.listen((state) {
        if (state == ProcessingState.completed) {
          // repeat mode kadang belum menangani file pendek; putar ulang manual.
          player.seek(Duration.zero);
          unawaited(player.play());
        }
      });
    } catch (_) {
      isLoading.value = false;
      _hasError = true;
      hasError.value = true;
    }
  }

  /// Menjeda pemutaran tanpa melepas sumbernya. Dipakai saat layar baca
  /// ditutup sementara (mis. berpindah ke layar lain) lalu kembali lagi.
  Future<void> pause() async => _player?.pause();

  Future<void> resume() async {
    if (_player != null && !_hasError) unawaited(_player!.play());
  }

  Future<void> toggleMute() async {
    _muted = !_muted;
    muted.value = _muted;
    try {
      await _player?.setVolume(_muted ? 0.0 : 0.5);
    } catch (_) {}
  }

  void dispose() {
    _stateSub?.cancel();
    _player?.dispose();
    _player = null;
    muted.dispose();
    hasError.dispose();
    isLoading.dispose();
  }
}

class MusicPlayerWidget extends StatelessWidget {
  final String musicTitle;
  final BackgroundMusicController controller;
  final VoidCallback onClose;

  const MusicPlayerWidget({
    super.key,
    required this.musicTitle,
    required this.controller,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: controller.hasError,
      builder: (context, hasError, _) {
        if (hasError) {
      return Container(
        height: 36,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: Colors.red.withAlpha(140), borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 16),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Failed to load music',
                style: TextStyle(color: Colors.white, fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            GestureDetector(
              onTap: onClose,
              child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
            ),
          ],
        ),
      );
        }

        return Container(
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(20)),
          child: Row(
            children: [
              Icon(Icons.music_note_rounded, color: Colors.white.withAlpha(200), size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  musicTitle,
                  style: TextStyle(color: Colors.white.withAlpha(220), fontSize: 12, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: 4),
              ValueListenableBuilder<bool>(
                valueListenable: controller.isLoading,
                builder: (context, loading, _) {
                  if (loading) {
                    return SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white.withAlpha(200)),
                      ),
                    );
                  }
                  return ValueListenableBuilder<bool>(
                    valueListenable: controller.muted,
                    builder: (context, isMuted, _) => GestureDetector(
                      onTap: controller.toggleMute,
                      child: Icon(
                        isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onClose,
                child: Icon(Icons.close_rounded, color: Colors.white.withAlpha(180), size: 18),
              ),
            ],
          ),
        );
      },
    );
  }
}
