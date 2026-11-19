import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/features/reader/widgets/external_link_reader.dart';

void main() {
  test('external reader accepts only public HTTPS story destinations', () {
    expect(
      safeExternalStoryUri('https://story.example/chapter?part=2#end')?.host,
      'story.example',
    );
    for (final value in [
      'http://story.example',
      'javascript:alert(1)',
      'https://u:p@story.example',
      'https://127.0.0.1/',
      'https://[::1]/',
      'https://10.0.0.1/',
      'https://localhost/',
      'https://home.local/',
      'https://story.example:8443/',
      'https://story.example/app.apk',
      'https://story.example/a%2Eexe',
      'https://altverse.web.id/author',
      'https://api.altverse.web.id/',
      'https://altverse.web.id./author',
      'https://nested.private.altverse.web.id./',
    ]) {
      expect(safeExternalStoryUri(value), isNull, reason: value);
    }
  });
  test('WebView navigation is constrained to the story origin', () {
    const source = 'https://story.example/one';
    expect(
      shouldAllowExternalNavigation(source, 'https://story.example/two?q=1'),
      isTrue,
    );
    expect(
      shouldAllowExternalNavigation(source, 'https://evil.example/two'),
      isFalse,
    );
    expect(
      shouldAllowExternalNavigation(source, 'intent://story.example/'),
      isFalse,
    );
    expect(
      shouldAllowExternalNavigation(source, 'https://story.example/app.apk'),
      isFalse,
    );
  });
  test('music accepts safe storage keys or public HTTPS URLs', () {
    for (final value in [
      'music/story.m4a',
      'r2://music/song.mp3',
      'https://cdn.example/song.mp3',
    ]) {
      expect(isSafeEpisodeMusic(value), isTrue, reason: value);
    }
    for (final value in [
      'javascript:alert(1)',
      'http://cdn.example/a.mp3',
      '../private/secret',
      'proofs/private.png',
      'https://127.0.0.1/a.mp3',
    ]) {
      expect(isSafeEpisodeMusic(value), isFalse, reason: value);
    }
  });
  test(
    'music references use the same public prefixes and storage limit as Go',
    () {
      for (final value in [
        'assets/song.mp3',
        'classic/song.mp3',
        'wallpapers/song.mp3',
      ]) {
        expect(isSafeEpisodeMusic(value), isTrue, reason: value);
      }
      for (final value in [
        'audio/song.mp3',
        'r2://audio/song.mp3',
        'au-modern/song.mp3',
        'media/song.mp3',
        'https://cdn.example/proofs/receipt.mp3',
        'https://cdn.example/private/receipt.mp3',
        'r2://music/${'a' * 503}',
      ]) {
        expect(isSafeEpisodeMusic(value), isFalse, reason: value);
      }
    },
  );
  test('HTTPS music rejects fragments while preserving query tokens', () {
    expect(
      isSafeEpisodeMusic('https://cdn.example/song.mp3#start=10'),
      isFalse,
    );
    expect(
      isSafeEpisodeMusic('https://cdn.example/song.mp3?token=abc%23def'),
      isTrue,
    );
    expect(isSafeEpisodeMusic('https://cdn.example/song.mp3#'), isTrue);
  });
  test('qualified reads accrue only active foreground time', () {
    final clock = ExternalReadClock();
    clock.add(const Duration(seconds: 10), foreground: true, loaded: true);
    clock.add(const Duration(seconds: 30), foreground: false, loaded: true);
    clock.add(const Duration(seconds: 20), foreground: true, loaded: false);
    expect(clock.qualified, isFalse);
    clock.add(const Duration(seconds: 5), foreground: true, loaded: true);
    expect(clock.qualified, isTrue);
  });
}
