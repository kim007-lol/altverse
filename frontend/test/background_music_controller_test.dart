import 'dart:async';
import 'package:au_reader/features/reader/widgets/music_player_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

class TestAudio extends Fake implements AudioPlayer {
  int plays = 0, pauses = 0;
  final events = StreamController<ProcessingState>.broadcast();
  @override
  Stream<ProcessingState> get processingStateStream => events.stream;
  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async => const Duration(minutes: 1);
  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> setLoopMode(LoopMode mode) async {}
  @override
  Future<void> play() async {
    plays++;
  }

  @override
  Future<void> pause() async {
    pauses++;
  }

  @override
  Future<void> stop() async {
    pauses++;
  }

  @override
  Future<void> dispose() async {
    await events.close();
  }
}

class DelayedStopAudio extends TestAudio {
  final stopAllowed = Completer<void>();
  @override
  Future<void> stop() async {
    await stopAllowed.future;
    return super.stop();
  }

  @override
  Future<void> dispose() async {
    await stopAllowed.future;
    return super.dispose();
  }
}

void main() {
  test(
    'clearing revoked music does not wait for a stalled native stop',
    () async {
      final audio = DelayedStopAudio();
      final music = BackgroundMusicController(playerFactory: () => audio);
      await music.load('https://music.example/track.mp3', autoplay: false);
      var cleared = false;
      final clearing = music.clear().then((_) => cleared = true);
      try {
        await Future<void>.delayed(Duration.zero);
        expect(cleared, isTrue);
        expect(music.isPlaying.value, isFalse);
      } finally {
        audio.stopAllowed.complete();
        await clearing;
        music.dispose();
      }
    },
  );

  test('late old-player cleanup cannot stop the replacement track', () async {
    final oldAudio = DelayedStopAudio();
    final newAudio = TestAudio();
    var created = 0;
    final music = BackgroundMusicController(
      playerFactory: () => created++ == 0 ? oldAudio : newAudio,
    );
    await music.load('https://music.example/old.mp3', autoplay: false);
    await music.clear();
    await music.load('https://music.example/new.mp3');
    oldAudio.stopAllowed.complete();
    await Future<void>.delayed(Duration.zero);
    expect(created, 2);
    expect(newAudio.plays, 1);
    expect(newAudio.pauses, 0);
    expect(music.isPlaying.value, isTrue);
    music.dispose();
  });

  test('user pause remains paused after the app resumes', () async {
    final audio = TestAudio();
    final music = BackgroundMusicController(playerFactory: () => audio);
    await music.load('https://music.example/track.mp3');
    await music.pause();
    await music.resume();
    expect(audio.plays, 1);
    expect(music.isPlaying.value, isFalse);
    music.dispose();
  });

  test('external episode music waits for explicit play', () async {
    final audio = TestAudio();
    final music = BackgroundMusicController(playerFactory: () => audio);
    await music.load('https://music.example/track.mp3', autoplay: false);
    await music.resume();
    expect(audio.plays, 0);
    await music.togglePlayback();
    expect(audio.plays, 1);
    await music.togglePlayback();
    await music.resume();
    expect(audio.plays, 1);
    music.dispose();
  });

  test(
    'lifecycle suspension resumes only a reader-selected playing track',
    () async {
      final audio = TestAudio();
      final music = BackgroundMusicController(playerFactory: () => audio);
      await music.load('https://music.example/track.mp3');
      await music.suspend();
      await music.resume();
      expect(audio.plays, 2);
      await music.clear();
      await music.resume();
      expect(audio.plays, 2);
      expect(music.isPlaying.value, isFalse);
      music.dispose();
    },
  );
}
