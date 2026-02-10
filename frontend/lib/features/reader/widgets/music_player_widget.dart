import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../../../core/l10n/app_strings.dart';

/// Pengendali musik latar yang hidup selama layar baca terbuka.
///
/// Sebelumnya AudioPlayer dimiliki MusicPlayerWidget, yang berada di dalam
/// toolbar. Toolbar di-unmount saat mode baca penuh, sehingga widgetnya ikut
/// di-dispose dan musik berhenti. Pemilik audio harus hidup lebih lama dari
/// toolbar, jadi player dipindah ke ReadingScreen dan widget hanya menampilkan
/// kontrolnya.
class BackgroundMusicController {
  BackgroundMusicController({AudioPlayer Function()? playerFactory})
    : _playerFactory = playerFactory ?? AudioPlayer.new;

  final AudioPlayer Function() _playerFactory;

  AudioPlayer? _player;
  StreamSubscription<ProcessingState>? _stateSub;
  String _loadedUrl = '';
  bool _muted = false;
  bool _hasError = false;
  bool _disposed = false, _wantsPlayback = false, _suspended = false;
  int _generation = 0;

  final ValueNotifier<bool> muted = ValueNotifier<bool>(false);
  final ValueNotifier<bool> hasError = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isLoading = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);

  /// Memuat dan memutar musik dari [url]. Aman dipanggil berulang: URL yang
  /// sama tidak memuat ulang, sehingga membuka/menutup toolbar tidak
  /// menghentikan atau me-restart lagu.
  Future<void> load(String url, {bool autoplay = true}) async {
    if (_disposed || url.isEmpty || (url == _loadedUrl && !_hasError)) return;
    final generation = ++_generation;
    _loadedUrl = url;
    _wantsPlayback = autoplay;
    isLoading.value = true;
    hasError.value = false;
    _hasError = false;

    try {
      final player = _player ??= _playerFactory();
      // Batalkan langganan lama supaya tidak menumpuk saat lagu berganti.
      await _stateSub?.cancel();
      await player.setAudioSource(AudioSource.uri(Uri.parse(url)));
      if (_disposed || generation != _generation) return;
      await player.setVolume(_muted ? 0.0 : 0.5);
      await player.setLoopMode(LoopMode.one);
      if (_disposed || generation != _generation) return;
      isLoading.value = false;
      isPlaying.value = _wantsPlayback && !_suspended;
      if (isPlaying.value) _play(player, generation);

      _stateSub = player.processingStateStream.listen((state) {
        if (!_disposed &&
            generation == _generation &&
            _wantsPlayback &&
            !_suspended &&
            state == ProcessingState.completed) {
          // repeat mode kadang belum menangani file pendek; putar ulang manual.
          unawaited(() async {
            try {
              await player.seek(Duration.zero);
              if (!_disposed &&
                  generation == _generation &&
                  _wantsPlayback &&
                  !_suspended) {
                _play(player, generation);
              }
            } catch (_) {
              _playbackError(generation);
            }
          }());
        }
      });
    } catch (_) {
      if (_disposed || generation != _generation) return;
      isLoading.value = false;
      isPlaying.value = false;
      _hasError = true;
      hasError.value = true;
    }
  }

  void _playbackError(int generation) {
    if (_disposed || generation != _generation) return;
    _hasError = true;
    hasError.value = true;
    isPlaying.value = false;
  }

  void _play(AudioPlayer player, int generation) {
    unawaited(
      player.play().catchError((Object _) => _playbackError(generation)),
    );
  }

  /// An explicit reader action must also cancel automatic resume intent.
  Future<void> pause() async {
    if (_disposed) return;
    _wantsPlayback = false;
    try {
      await _player?.pause();
    } catch (_) {}
    if (!_disposed) isPlaying.value = false;
  }

  /// A temporary lifecycle interruption preserves the reader's play choice.
  Future<void> suspend() async {
    if (_disposed) return;
    _suspended = true;
    try {
      await _player?.pause();
    } catch (_) {}
    if (!_disposed) isPlaying.value = false;
  }

  Future<void> resume() async {
    if (_disposed) return;
    _suspended = false;
    if (_wantsPlayback && _player != null && !_hasError && !isLoading.value) {
      isPlaying.value = true;
      _play(_player!, _generation);
    }
  }

  /// Remove authorization-sensitive media when a reader document is replaced.
  Future<void> clear() async {
    if (_disposed) return;
    _generation++;
    _loadedUrl = '';
    _wantsPlayback = false;
    _hasError = false;
    isPlaying.value = false;
    isLoading.value = false;
    hasError.value = false;
    final stateSub = _stateSub;
    _stateSub = null;
    final player = _player;
    _player = null;
    // Detach the old native player synchronously. Revoked reader content must
    // disappear and refetch even if a platform audio operation never completes.
    // A subsequent load owns a new player, so delayed cleanup cannot stop it.
    if (stateSub != null) {
      unawaited(stateSub.cancel().catchError((Object _) {}));
    }
    if (player != null) unawaited(player.dispose().catchError((Object _) {}));
  }

  Future<void> togglePlayback() async {
    if (_disposed || _hasError || isLoading.value) return;
    _wantsPlayback = !isPlaying.value;
    if (_wantsPlayback) {
      await resume();
    } else {
      await pause();
    }
  }

  Future<void> setMuted(bool value) async {
    if (_disposed) return;
    _muted = value;
    muted.value = value;
    try {
      await _player?.setVolume(value ? 0.0 : 0.5);
    } catch (_) {}
  }

  Future<void> toggleMute() async {
    if (_disposed) return;
    _muted = !_muted;
    muted.value = _muted;
    try {
      await _player?.setVolume(_muted ? 0.0 : 0.5);
    } catch (_) {}
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _stateSub?.cancel();
    _player?.dispose();
    _player = null;
    muted.dispose();
    hasError.dispose();
    isLoading.dispose();
    isPlaying.dispose();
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
            height: 44,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.red.withAlpha(140),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppStrings.of(context).tr(
                      'Unable to play music',
                      'Musik belum dapat diputar',
                    ),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                GestureDetector(
                  onTap: onClose,
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ],
            ),
          );
        }

        return Container(
          height: 44,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(140),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(
                Icons.music_note_rounded,
                color: Colors.white.withAlpha(200),
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  musicTitle,
                  style: TextStyle(
                    color: Colors.white.withAlpha(220),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: 4),
              ValueListenableBuilder<bool>(
                valueListenable: controller.isPlaying,
                builder: (context, playing, _) => IconButton(
                  tooltip: playing ? 'Jeda musik' : 'Putar musik',
                  onPressed: controller.togglePlayback,
                  icon: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: controller.isLoading,
                builder: (context, loading, _) {
                  if (loading) {
                    return SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Colors.white.withAlpha(200),
                        ),
                      ),
                    );
                  }
                  return ValueListenableBuilder<bool>(
                    valueListenable: controller.muted,
                    builder: (context, isMuted, _) => GestureDetector(
                      onTap: controller.toggleMute,
                      child: Icon(
                        isMuted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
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
                child: Icon(
                  Icons.close_rounded,
                  color: Colors.white.withAlpha(180),
                  size: 18,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
