import 'api_service.dart';

/// A stored OS notification can outlive the account that received it. Use the
/// existing user-scoped mark-read endpoint before routing any push metadata.
Future<void> dispatchOwnedPushNotification({
  required Map<String, dynamic> notification,
  required int userId,
  required bool Function() isCurrentSession,
  required void Function(Map<String, dynamic>) onOwned,
  required void Function() onRejected,
  Future<ApiResponse> Function(int)? markRead,
}) async {
  if (userId <= 0 || !isCurrentSession()) return;
  final rawId = notification['id'];
  final decimal = rawId is int
      ? '$rawId'
      : rawId is String
      ? rawId
      : '';
  final id = RegExp(r'^[1-9][0-9]{0,18}$').hasMatch(decimal)
      ? int.tryParse(decimal)
      : null;
  if (id == null || id <= 0) {
    onRejected();
    return;
  }
  ApiResponse? response;
  try {
    response =
        await (markRead ??
            (id) => ApiService.post('notifications/$id/read', body: {}))(id);
  } catch (_) {
    // Offline or rejected ownership permits only the current user's inbox.
  }
  if (!isCurrentSession()) return;
  if (response?.success == true) {
    onOwned(notification);
  } else {
    onRejected();
  }
}
