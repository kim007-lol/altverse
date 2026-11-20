import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/api_service.dart';
import 'ai_studio_models.dart';

abstract class AiStudioApi {
  Future<ApiResponse> state(int episodeId);
  Future<ApiResponse> start(
    int episodeId,
    String action,
    Map<String, dynamic> body,
  );
  Future<ApiResponse> job(int episodeId, String jobId);
  Future<ApiResponse> jobByRequest(int episodeId, String requestId);
  Future<ApiResponse> cancel(int episodeId, String jobId);
  Future<ApiResponse> blueprint(int episodeId, Map<String, dynamic> body);
  Future<ApiResponse> apply(int episodeId, Map<String, dynamic> body);
  Future<ApiResponse> undo(int episodeId, Map<String, dynamic> body);
  Future<ApiResponse> recap(int episodeId, Map<String, dynamic> body);
  Future<ApiResponse> memory(int seriesId);
  Future<ApiResponse> saveMemory(int seriesId, Map<String, dynamic> body);
  Future<ApiResponse> attachment(int episodeId, File file, String requestId);
}

class LiveAiStudioApi implements AiStudioApi {
  String _episode(int id) => 'author/episodes/$id/ai';
  String _memory(int id) => 'author/series/$id/ai/memory';
  @override
  Future<ApiResponse> state(int episodeId) =>
      ApiService.get('${_episode(episodeId)}/state', forceRefresh: true);
  @override
  Future<ApiResponse> start(
    int episodeId,
    String action,
    Map<String, dynamic> body,
  ) {
    if (!['chat', 'prepare', 'inline-assist', 'digest'].contains(action)) {
      throw ArgumentError.value(action);
    }
    return ApiService.post('${_episode(episodeId)}/$action', body: body);
  }

  @override
  Future<ApiResponse> job(int episodeId, String jobId) => ApiService.get(
    '${_episode(episodeId)}/jobs/${Uri.encodeComponent(jobId)}',
    forceRefresh: true,
  );
  @override
  Future<ApiResponse> jobByRequest(
    int episodeId,
    String requestId,
  ) => ApiService.get(
    '${_episode(episodeId)}/jobs/by-request/${Uri.encodeComponent(requestId)}',
    forceRefresh: true,
  );
  @override
  Future<ApiResponse> cancel(int episodeId, String jobId) => ApiService.delete(
    '${_episode(episodeId)}/jobs/${Uri.encodeComponent(jobId)}',
  );
  @override
  Future<ApiResponse> blueprint(int episodeId, Map<String, dynamic> body) =>
      ApiService.put('${_episode(episodeId)}/blueprint', body: body);
  @override
  Future<ApiResponse> apply(int episodeId, Map<String, dynamic> body) =>
      ApiService.post('${_episode(episodeId)}/apply', body: body);
  @override
  Future<ApiResponse> undo(int episodeId, Map<String, dynamic> body) =>
      ApiService.post('${_episode(episodeId)}/undo', body: body);
  @override
  Future<ApiResponse> recap(int episodeId, Map<String, dynamic> body) =>
      ApiService.post('${_episode(episodeId)}/recap', body: body);
  @override
  Future<ApiResponse> memory(int seriesId) =>
      ApiService.get(_memory(seriesId), forceRefresh: true);
  @override
  Future<ApiResponse> saveMemory(int seriesId, Map<String, dynamic> body) =>
      ApiService.patch(_memory(seriesId), body: body);
  @override
  Future<ApiResponse> attachment(int episodeId, File file, String requestId) =>
      ApiService.multipart(
        '${_episode(episodeId)}/attachments',
        files: {'file': file},
        fields: {'request_id': requestId},
      );
}

/// Retain an uncertain upload's identity while this account-scoped sheet is open.
/// The server compares the actual bytes before replaying a private attachment.
class AiAttachmentRequestIds {
  final _requests = <String, String>{};
  final _expires = <String, DateTime>{};
  Future<String> forFile(File file) async {
    final stat = await file.stat();
    final key =
        '${file.path}|${stat.size}|${stat.modified.microsecondsSinceEpoch}';
    final existing = _requests[key];
    final expiry = _expires[existing];
    if (expiry != null && !expiry.isAfter(DateTime.now())) {
      _requests.remove(key);
      _expires.remove(existing);
    }
    return _requests.putIfAbsent(key, aiRequestId);
  }

  void rememberExpiry(String requestId, DateTime? expiresAt) {
    if (expiresAt != null) _expires[requestId] = expiresAt;
  }

  void clear() {
    _requests.clear();
    _expires.clear();
  }
}

/// Only a job pointer is stored locally, never screenshots, provider keys or
/// model output. The server session remains authoritative after app restart.
class AiPendingJobStore {
  AiPendingJobStore(String account, int seriesId, int episodeId)
    : key = 'ai_job_v1_${Uri.encodeComponent(account)}_${seriesId}_$episodeId';
  final String key;
  Future<void> save({
    required String requestId,
    required String action,
    String? jobId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({'request_id': requestId, 'action': action, 'job_id': jobId}),
    );
  }

  Future<Map<String, dynamic>?> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(key);
    try {
      return raw == null ? null : aiMap(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async =>
      (await SharedPreferences.getInstance()).remove(key);
}
