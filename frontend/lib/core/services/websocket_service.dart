import 'dart:async';

import '../constants/api_constants.dart';
import '../constants/api_endpoints.dart';
import 'api_service.dart';

/// Issues a fresh ticket for each socket attempt. The access token stays in
/// the HTTPS Authorization header submitted by ApiService.
class WebSocketService {
  const WebSocketService();
  static final _events = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get notifications => _events.stream;

  void publishNotification(Map<String, dynamic> data) => _events.add(data);

  Future<Uri?> issueConnectionUri() async {
    final base = Uri.tryParse(ApiConstants.baseUrl);
    if (base == null || !base.hasAuthority ||
        (base.scheme != 'https' && base.scheme != 'http')) {
      return null;
    }
    final response = await ApiService.post(ApiEndpoints.wsTicket, body: {});
    final data = response.payload;
    final ticket = data is Map ? data['ticket'] : null;
    if (!response.success || ticket is! String || ticket.isEmpty) return null;

    final prefix = base.path.replaceFirst(RegExp(r'/api/v1/?$'), '')
        .replaceFirst(RegExp(r'/$'), '');
    return Uri(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: '$prefix/ws',
      queryParameters: {'ticket': ticket},
    );
  }
}
