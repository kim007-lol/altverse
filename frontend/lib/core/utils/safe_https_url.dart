import 'package:url_launcher/url_launcher.dart';

Uri? safeHttpsUri(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
      uri.userInfo.isNotEmpty || !uri.hasAuthority) {
    return null;
  }
  return uri;
}

Future<bool> safeLaunchHttpsUrl(
  String input, {
  LaunchMode mode = LaunchMode.externalApplication,
}) async {
  final uri = safeHttpsUri(input);
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: mode);
  } catch (_) {
    return false;
  }
}
