Uri? _publicHttpsUri(String raw, {bool externalStory = false}) {
  if (raw.length > 1024 || RegExp(r'[\x00-\x20\\]').hasMatch(raw)) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.host.isEmpty ||
      (uri.hasPort && uri.port != 443)) {
    return null;
  }
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  if (!host.contains('.') ||
      host.contains(':') ||
      RegExp(r'^[0-9.]+$').hasMatch(host) ||
      [
        'localhost',
        '.localhost',
        '.local',
        '.internal',
      ].any((suffix) => host == suffix || host.endsWith(suffix))) {
    return null;
  }
  if (externalStory &&
      (host == 'altverse.web.id' || host.endsWith('.altverse.web.id'))) {
    return null;
  }
  return uri;
}

Uri? safeExternalStoryUri(String raw) {
  final uri = _publicHttpsUri(raw, externalStory: true);
  if (uri == null ||
      RegExp(
        r'\.(apk|exe|msi|dmg|ipa|zip|rar|7z|pdf)$',
        caseSensitive: false,
      ).hasMatch(uri.path)) {
    return null;
  }
  return uri;
}

bool shouldAllowExternalNavigation(String initialUrl, String targetUrl) {
  final initial = safeExternalStoryUri(initialUrl);
  final target = safeExternalStoryUri(targetUrl);
  return initial != null && target != null && initial.origin == target.origin;
}

bool isSafeEpisodeMusic(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return true;
  if (value.length > 512) return false;
  if (value.startsWith('https://')) {
    final uri = _publicHttpsUri(value);
    if (uri == null || uri.fragment.isNotEmpty) return false;
    final path = uri.path.toLowerCase().replaceFirst(RegExp(r'^/'), '');
    return !path.startsWith('proofs/') &&
        !path.startsWith('private/') &&
        !path.contains('/proofs/');
  }
  final key = value.startsWith('r2://') ? value.substring(5) : value;
  if (key.contains('..') ||
      key.contains('\\') ||
      key.contains('?') ||
      key.contains('#') ||
      RegExp(r'[\x00-\x20%]').hasMatch(key)) {
    return false;
  }
  return [
    'episodes/',
    'avatars/',
    'banners/',
    'covers/',
    'classic/',
    'music/',
    'assets/',
    'wallpapers/',
  ].any(key.startsWith);
}

class ExternalReadClock {
  Duration elapsed = Duration.zero;
  bool get qualified => elapsed >= const Duration(seconds: 15);
  void add(Duration delta, {required bool foreground, required bool loaded}) {
    if (foreground && loaded && delta > Duration.zero) {
      elapsed += delta;
    }
  }
}
