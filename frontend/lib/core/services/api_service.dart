import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:flutter/foundation.dart';
import '../constants/api_constants.dart';
import '../constants/api_endpoints.dart';
import '../l10n/app_strings.dart';
import 'session_storage.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  static String _languageCode = 'en';
  static String get languageCode => _languageCode;
  static void setLanguageCode(String code) {
    final normalized = code.trim().toLowerCase().startsWith('id') ? 'id' : 'en';
    if (_languageCode != normalized) {
      _languageCode = normalized;
      _instance._cacheVersion++;
      _instance._getCache.clear();
      _instance._staleCache.clear();
      _instance._inFlightGet.clear();
    }
  }

  static const Duration _timeout = Duration(seconds: 12);

  /// Unggah aset episode bisa besar (PNG halaman mentah) dan server sempat
  /// mengompresi/transcode sebelum menjawab, jadi plafon request JSON biasa
  /// terlalu ketat untuk jalur ini.
  static const Duration _uploadTimeout = Duration(seconds: 180);
  final http.Client _defaultClient = IOClient(
    HttpClient()
      ..idleTimeout = const Duration(seconds: 6)
      ..connectionTimeout = const Duration(seconds: 8)
      ..maxConnectionsPerHost = 6,
  );
  http.Client? _testClient;
  http.Client get _client => _testClient ?? _defaultClient;
  String? _token;
  String? _refreshToken;
  int _sessionVersion = 0;
  int _cacheVersion = 0;

  /// Guards against a thundering herd of refreshes: concurrent 401s all await
  /// the same in-flight refresh instead of each firing their own.
  Future<ApiResponse>? _refreshInFlight;

  /// Singleflight deduplication untuk GET identik yang sedang berjalan agar
  /// beberapa widget di layar yang sama tidak mengirim request ganda ke server.
  final Map<String, Future<ApiResponse>> _inFlightGet = {};

  /// L1 fresh cache untuk GET agar perpindahan tab/halaman terasa instan (0ms)
  /// tanpa memicu request jaringan berulang. Dihapus saat ada mutasi.
  final Map<String, ({ApiResponse response, DateTime expiresAt})> _getCache =
      {};
  static const Duration _getCacheTtl = Duration(minutes: 5);

  /// L2 stale-while-revalidate cache yang bertahan lintas mutasi dan TTL selama
  /// sesi pengguna aktif, sehingga halaman yang pernah dibuka langsung tampil
  /// instan tanpa layar loading sambil menyegarkan data di background.
  final Map<String, ApiResponse> _staleCache = {};

  /// Callback invoked when the session cannot be recovered (refresh failed or
  /// no refresh token). AuthProvider sets this to trigger a logout.
  static void Function()? onForceLogout;

  Future<void> setToken(String token) async {
    if (_token != token) {
      _sessionVersion++;
      _getCache.clear();
      _staleCache.clear();
      _inFlightGet.clear();
      _refreshInFlight = null;
    }
    _token = token;
    await SessionStorage.write('auth_token', token);
  }

  Future<void> loadToken() async {
    final version = _sessionVersion;
    final token = await SessionStorage.read('auth_token');
    if (version == _sessionVersion) _token = token;
  }

  Future<void> clearToken() async {
    _sessionVersion++;
    _refreshInFlight = null;
    _token = null;
    _refreshToken = null;
    _getCache.clear();
    _staleCache.clear();
    _inFlightGet.clear();
    await SessionStorage.clear();
  }

  Future<void> setRefreshToken(String? token) async {
    _refreshToken = token;
    await SessionStorage.write('refresh_token', token);
  }

  Future<void> loadRefreshToken() async {
    final version = _sessionVersion;
    final token = await SessionStorage.read('refresh_token');
    if (version == _sessionVersion) _refreshToken = token;
  }

  String? get token => _token;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'Accept-Language': _languageCode,
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  // ─── Static HTTP Methods (delegate to singleton) ───

  static ApiResponse? getCached(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) {
    return _instance._getCached(endpoint, queryParams: queryParams);
  }

  /// Explicit cache invalidation helper for mutations triggered outside
  /// standard REST helpers (e.g. Studio publish/duplicate wrappers).
  static void invalidateCacheFor(String endpoint) {
    _instance._invalidateCacheFor(endpoint);
  }

  static Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    bool forceRefresh = false,
  }) async {
    return _instance._get(
      endpoint,
      queryParams: queryParams,
      forceRefresh: forceRefresh,
    );
  }

  static Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    return _instance._post(endpoint, body: body);
  }

  static Future<ApiResponse> put(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    return _instance._put(endpoint, body: body);
  }

  static Future<ApiResponse> patch(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    return _instance._patch(endpoint, body: body);
  }

  static Future<ApiResponse> delete(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async {
    return _instance._delete(endpoint, body: body);
  }

  @visibleForTesting
  static void setClientForTesting(http.Client? client) {
    _instance._testClient = client;
    _instance._getCache.clear();
    _instance._staleCache.clear();
    _instance._inFlightGet.clear();
  }

  // ─── Image URL Helper ───

  /// Returns a full public online URL from Cloudflare R2 (`R2_PUBLIC_URL`).
  ///
  /// Mendukung:
  /// - key relatif bucket (`episodes/...`, `covers/...`, `avatars/...`, `banners/...`, `au-modern/...`, `docs/...`)
  /// - skema internal `r2://<key>`
  /// - URL R2 `pub-f5ef4dcb047c458ba79723646fa83618.r2.dev` (otomatis ikut berubah bila `R2_PUBLIC_URL` diganti ke custom domain)
  /// - URL lokal lama (`/images/<key>`) yang langsung diarahkan ke R2 publik online.
  static String getImageUrl(String? path) {
    if (path == null || path.trim().isEmpty) return '';
    final raw = path.trim();
    final lower = raw.toLowerCase();
    if (lower.startsWith('javascript:') ||
        lower.startsWith('vbscript:') ||
        lower.startsWith('data:') ||
        lower.startsWith('file:') ||
        lower.startsWith('about:') ||
        lower.startsWith('blob:') ||
        raw.contains('..') ||
        raw.contains('\\')) {
      return '';
    }
    final r2Base = ApiConstants.r2PublicUrl;

    if (raw.startsWith('r2://')) {
      final key = raw.substring(5).replaceFirst(RegExp(r'^/+'), '');
      if (key.startsWith('proofs/') || key.startsWith('private/')) return '';
      return '$r2Base/$key';
    }

    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      if (raw.startsWith(ApiConstants.defaultR2PublicUrl) &&
          r2Base != ApiConstants.defaultR2PublicUrl) {
        final suffix = raw.substring(ApiConstants.defaultR2PublicUrl.length);
        return '$r2Base$suffix';
      }
      final imgIdx = raw.indexOf('/images/');
      if (imgIdx != -1 &&
          (raw.contains('127.0.0.1') ||
              raw.contains('localhost') ||
              raw.contains('10.0.2.2') ||
              raw.contains('192.168.'))) {
        final key = raw.substring(imgIdx + '/images/'.length);
        if (key.startsWith('proofs/') || key.startsWith('private/')) return '';
        return '$r2Base/$key';
      }
      return raw;
    }

    var cleanPath = raw.startsWith('/') ? raw.substring(1) : raw;
    if (cleanPath.startsWith('images/')) {
      cleanPath = cleanPath.substring('images/'.length);
    }
    if (cleanPath.startsWith('proofs/') || cleanPath.startsWith('private/')) {
      return '';
    }
    return '$r2Base/$cleanPath';
  }

  /// Resolves an image path to a URL served by the Go image proxy.
  /// Sebelumnya sempat mencoba endpoint pre-signed `public/image-url` yang
  /// tidak pernah didaftarkan di backend - setiap panggilan 404 lalu jatuh ke
  /// proxy ini juga, jadi round-trip-nya dihapus.
  static Future<String> getPresignedImageUrl(String? path) async {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    return getImageUrl(path);
  }

  // ─── Multipart Upload ───

  /// Send a multipart/form-data request (for file uploads like avatar, cover).
  static Future<ApiResponse> multipart(
    String endpoint, {
    Map<String, String>? fields,
    Map<String, File>? files,
    String method = 'POST',
    Duration? timeout,
  }) async {
    final cleanEndpoint = endpoint.startsWith('/')
        ? endpoint.substring(1)
        : endpoint;
    final uri = Uri.parse('${ApiConstants.baseUrl}/$cleanEndpoint');

    // Request dibangun ulang tiap percobaan: MultipartRequest tidak bisa dikirim
    // dua kali, sedangkan _send perlu mengulang setelah refresh token.
    Future<http.Response> doRequest() async {
      final request = http.MultipartRequest(method, uri);
      if (_instance._token != null) {
        request.headers['Authorization'] = 'Bearer ${_instance._token}';
      }
      request.headers['Accept'] = 'application/json';
      request.headers['Accept-Language'] = _languageCode;

      if (fields != null) {
        request.fields.addAll(fields);
      }
      if (files != null) {
        for (final entry in files.entries) {
          request.files.add(
            await http.MultipartFile.fromPath(entry.key, entry.value.path),
          );
        }
      }

      // Share the same transport as JSON requests (connection reuse, session
      // boundaries, and injected transports in integration tests).
      final streamedResponse = await _instance._client
          .send(request)
          .timeout(timeout ?? _uploadTimeout);
      return http.Response.fromStream(streamedResponse);
    }

    // Lewat _send supaya upload juga ikut di-refresh saat token kedaluwarsa,
    // sama seperti request JSON lainnya.
    _instance._invalidateCacheFor(endpoint);
    return _instance
        ._send(doRequest)
        .then((res) => _instance._completeMutation(endpoint, res));
  }

  // ─── Upload aset episode ───

  /// Kirim satu file ke backend untuk disimpan ke R2.
  ///
  /// Alur lama (minta presigned URL lalu PUT langsung ke bucket) dihapus:
  /// file yang tidak lewat server tidak pernah disniff, tidak dibatasi, dan
  /// tidak dikompresi. Sekarang backend yang memproses, jadi payload berisi
  /// `path`, `public_url`, `stored_bytes`, `savings_percent`, dan `note`.
  static Future<ApiResponse> uploadMedia(File file, {String field = 'file'}) {
    return multipart(ApiConstants.uploadMedia, files: {field: file});
  }

  // ─── Fase 3: Universe, Unified Cast & Backup/Restore ───

  static Future<ApiResponse> listUniverses({bool forceRefresh = false}) {
    return get(ApiEndpoints.authorUniverses, forceRefresh: forceRefresh);
  }

  static Future<ApiResponse> createUniverse({
    required String name,
    String premise = '',
    String coverUrl = '',
  }) {
    return post(
      ApiEndpoints.authorUniverses,
      body: {
        'name': name.trim(),
        if (premise.trim().isNotEmpty) 'premise': premise.trim(),
        if (coverUrl.trim().isNotEmpty) 'cover_url': coverUrl.trim(),
      },
    );
  }

  static Future<ApiResponse> getUniverse(
    int universeId, {
    bool forceRefresh = false,
  }) {
    return get(
      ApiEndpoints.authorUniverseDetail(universeId),
      forceRefresh: forceRefresh,
    );
  }

  static Future<ApiResponse> updateUniverse(
    int universeId, {
    required String name,
    String premise = '',
    String coverUrl = '',
  }) {
    return put(
      ApiEndpoints.authorUniverseDetail(universeId),
      body: {
        'name': name.trim(),
        'premise': premise.trim(),
        'cover_url': coverUrl.trim(),
      },
    );
  }

  static Future<ApiResponse> deleteUniverse(int universeId) {
    return delete(ApiEndpoints.authorUniverseDetail(universeId));
  }

  static Future<ApiResponse> listUniverseCharacters(
    int universeId, {
    bool forceRefresh = true,
  }) {
    return get(
      ApiEndpoints.authorUniverseCharacters(universeId),
      forceRefresh: forceRefresh,
    );
  }

  static Future<ApiResponse> upsertUniverseCharacter(
    int universeId,
    Map<String, dynamic> character,
  ) {
    return post(
      ApiEndpoints.authorUniverseCharacters(universeId),
      body: character,
    );
  }

  static Future<ApiResponse> deleteUniverseCharacter(
    int universeId,
    String charKey,
  ) {
    return delete(
      ApiEndpoints.authorUniverseCharacterDelete(universeId, charKey),
    );
  }

  static Future<ApiResponse> getCastSources({bool forceRefresh = true}) {
    return get(ApiEndpoints.authorCastSources, forceRefresh: forceRefresh);
  }

  static Future<ApiResponse> importClassicCharacters(
    int seriesId, {
    required String sourceType,
    required int sourceId,
    List<String>? charKeys,
  }) {
    return post(
      ApiEndpoints.authorClassicCharactersImport(seriesId),
      body: {
        'source_type': sourceType,
        'source_id': sourceId,
        if (charKeys != null && charKeys.isNotEmpty) 'char_keys': charKeys,
      },
    );
  }

  static Future<ApiResponse> importModernCharacters(
    int seriesId, {
    required String sourceType,
    required int sourceId,
    List<Map<String, dynamic>>? existingCharacters,
    List<String>? charKeys,
  }) {
    return post(
      ApiEndpoints.authorModernCharactersImport(seriesId),
      body: {
        'source_type': sourceType,
        'source_id': sourceId,
        'existing_characters': ?existingCharacters,
        if (charKeys != null && charKeys.isNotEmpty) 'char_keys': charKeys,
      },
    );
  }

  static Future<ApiResponse> exportClassicEpisodeBackup(int episodeId) {
    return get(
      ApiEndpoints.authorEpisodeClassicBackup(episodeId),
      forceRefresh: true,
    );
  }

  static Future<ApiResponse> restoreClassicEpisodeBackup(
    int episodeId, {
    required String mode,
    required Map<String, dynamic> backup,
  }) {
    return post(
      ApiEndpoints.authorEpisodeClassicRestore(episodeId),
      body: {'mode': mode, 'backup': backup},
    );
  }

  // ─── Internal Instance Methods ───

  Uri _buildUri(String endpoint, {Map<String, dynamic>? queryParams}) {
    final cleanEndpoint = endpoint.startsWith('/')
        ? endpoint.substring(1)
        : endpoint;
    final base = ApiConstants.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    var uri = Uri.parse('$base/$cleanEndpoint');
    if (queryParams != null && queryParams.isNotEmpty) {
      final merged = <String, String>{
        ...uri.queryParameters,
        ...queryParams.map((key, value) => MapEntry(key, value.toString())),
      };
      uri = uri.replace(queryParameters: merged);
    }
    return uri;
  }

  ApiResponse? _getCached(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) {
    final cacheKey = _buildUri(endpoint, queryParams: queryParams).toString();
    final fresh = _getCache[cacheKey];
    if (fresh != null) return fresh.response;
    return _staleCache[cacheKey];
  }

  Future<ApiResponse> _get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
    bool forceRefresh = false,
  }) {
    final uri = _buildUri(endpoint, queryParams: queryParams);
    final cacheKey = uri.toString();
    debugPrint('[api] _get calling: $uri');
    if (!forceRefresh) {
      final cached = _getCache[cacheKey];
      if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
        return Future.value(cached.response);
      }
    }
    final inFlight = _inFlightGet[cacheKey];
    if (inFlight != null) return inFlight;

    final sessionVersion = _sessionVersion;
    final cacheVersion = _cacheVersion;
    late final Future<ApiResponse> future;
    future = _send(() => _client.get(uri, headers: _headers).timeout(_timeout))
        .then((res) {
          if (res.success &&
              sessionVersion == _sessionVersion &&
              cacheVersion == _cacheVersion) {
            if (_getCache.length > 200) {
              _getCache.remove(_getCache.keys.first);
            }
            if (_staleCache.length > 250) {
              _staleCache.remove(_staleCache.keys.first);
            }
            _getCache[cacheKey] = (
              response: res,
              expiresAt: DateTime.now().add(_getCacheTtl),
            );
            _staleCache[cacheKey] = res;
          }
          return res;
        })
        .whenComplete(() {
          // Map.remove returns the stored Future. Returning it from whenComplete
          // makes this request await itself, so every uncached GET hangs forever.
          if (identical(_inFlightGet[cacheKey], future)) {
            _inFlightGet.remove(cacheKey);
          }
        });

    _inFlightGet[cacheKey] = future;
    return future;
  }

  void _invalidateCacheFor(String endpoint) {
    _cacheVersion++;
    _inFlightGet.clear();
    final ep = endpoint.toLowerCase();
    if (ep.contains('auth/login') ||
        ep.contains('auth/logout') ||
        ep.contains('auth/register') ||
        ep.contains('auth/switch-role')) {
      _getCache.clear();
      _staleCache.clear();
      return;
    }
    if (ep.contains('wallet/tip') ||
        ep.contains('/unlock') ||
        ep.contains('topup') ||
        ep.contains('withdrawal')) {
      bool isFinancialOrProfile(String key) =>
          key.contains('wallet') ||
          key.contains('transaction') ||
          key.contains('withdrawal') ||
          key.contains('topup') ||
          key.contains('auth/me') ||
          key.contains('profile') ||
          key.contains('author') ||
          key.contains('series') ||
          key.contains('episode') ||
          key.contains('dashboard');
      _getCache.removeWhere((k, _) => isFinancialOrProfile(k.toLowerCase()));
      _staleCache.removeWhere((k, _) => isFinancialOrProfile(k.toLowerCase()));
      return;
    }
    if (ep.contains('notifications') || ep.contains('track/read')) {
      _removeMatchingKeys(
        (k) => k.contains('/reader/history') || k.contains('/notifications'),
      );
      return;
    }
    if (ep.contains('bookmark')) {
      _removeMatchingKeys(
        (k) =>
            k.contains('bookmark') ||
            k.contains('library') ||
            k.contains('series'),
      );
      return;
    }
    if (ep.contains('missions') || ep.contains('gamification')) {
      _removeMatchingKeys(
        (k) =>
            k.contains('missions') ||
            k.contains('gamification') ||
            k.contains('profile') ||
            k.contains('auth/me') ||
            k.contains('badges') ||
            k.contains('leaderboard'),
      );
      return;
    }
    if (ep.contains('follow')) {
      _removeMatchingKeys(
        (k) =>
            k.contains('follow') ||
            k.contains('series') ||
            k.contains('author') ||
            k.contains('profile') ||
            k.contains('/reader/fyp'),
      );
      return;
    }
    if (ep.contains('comment')) {
      _removeMatchingKeys(
        (k) =>
            k.contains('comment') ||
            k.contains('episode') ||
            k.contains('series'),
      );
      return;
    }
    if (ep.contains('series') ||
        ep.contains('episode') ||
        ep.contains('pages') ||
        ep.contains('universe') ||
        ep.contains('cast-sources')) {
      _removeMatchingKeys(
        (k) =>
            k.contains('series') ||
            k.contains('episode') ||
            k.contains('author') ||
            k.contains('universe') ||
            k.contains('cast-sources') ||
            k.contains('/reader/fyp') ||
            k.contains('/reader/search'),
      );
      return;
    }
    if (ep.contains('profile')) {
      _removeMatchingKeys(
        (k) => k.contains('profile') || k.contains('auth/me'),
      );
      return;
    }
    final segment = ep.split('/').where((s) => s.isNotEmpty).take(2).join('/');
    if (segment.isNotEmpty) {
      _removeMatchingKeys((k) => k.contains(segment));
    }
  }

  void _removeMatchingKeys(bool Function(String key) predicate) {
    _getCache.removeWhere((k, _) => predicate(k));
    _staleCache.removeWhere((k, _) => predicate(k));
  }

  Future<ApiResponse> _post(String endpoint, {Map<String, dynamic>? body}) {
    _invalidateCacheFor(endpoint);
    final uri = _buildUri(endpoint);
    final encoded = body != null ? jsonEncode(body) : null;
    // Endpoint auth publik: 401 di sini bukan sesi kedaluwarsa, jadi jangan
    // memicu refresh token / force-logout (forgot-password justru dipakai
    // saat user tidak bisa masuk).
    final isSignIn = const [
      'auth/login',
      'auth/register',
      'auth/google',
      'auth/forgot-password',
    ].any((path) => uri.path.endsWith('/$path'));
    return _send(
      () =>
          _client.post(uri, headers: _headers, body: encoded).timeout(_timeout),
      recoverSession: !isSignIn,
    ).then((res) => _completeMutation(endpoint, res));
  }

  Future<ApiResponse> _put(String endpoint, {Map<String, dynamic>? body}) {
    _invalidateCacheFor(endpoint);
    final uri = _buildUri(endpoint);
    final encoded = body != null ? jsonEncode(body) : null;
    return _send(
      () =>
          _client.put(uri, headers: _headers, body: encoded).timeout(_timeout),
    ).then((res) => _completeMutation(endpoint, res));
  }

  Future<ApiResponse> _patch(String endpoint, {Map<String, dynamic>? body}) {
    _invalidateCacheFor(endpoint);
    final uri = _buildUri(endpoint);
    final encoded = body != null ? jsonEncode(body) : null;
    return _send(
      () => _client
          .patch(uri, headers: _headers, body: encoded)
          .timeout(_timeout),
    ).then((res) => _completeMutation(endpoint, res));
  }

  Future<ApiResponse> _delete(String endpoint, {Map<String, dynamic>? body}) {
    _invalidateCacheFor(endpoint);
    final uri = _buildUri(endpoint);
    return _send(
      () => _client.delete(uri, headers: _headers, body: body == null ? null : jsonEncode(body)).timeout(_timeout),
    ).then((res) => _completeMutation(endpoint, res));
  }

  ApiResponse _completeMutation(String endpoint, ApiResponse res) {
    if (res.success) _invalidateCacheFor(endpoint);
    return res;
  }

  /// Runs an HTTP request and, on a 401 with a stored refresh token, transparently
  /// refreshes the access token (single-flight) and retries the request once.
  /// Only rejected credentials expire a session; a refresh outage is retryable.
  Future<ApiResponse> _send(
    Future<http.Response> Function() doRequest, {
    bool recoverSession = true,
  }) async {
    final sessionVersion = _sessionVersion;
    final sentToken = _token;
    http.Response response;
    try {
      response = await doRequest();
      debugPrint(
        '[api] HTTP response: ${response.statusCode} (body len=${response.body.length})',
      );
    } on TimeoutException {
      debugPrint('[api] HTTP timeout');
      return ApiResponse(
        success: false,
        message: AppStrings.current.networkTimeoutMessage,
      );
    } catch (e) {
      debugPrint('[api] request failed: $e');
      return ApiResponse(
        success: false,
        message: AppStrings.current.networkOfflineMessage,
      );
    }

    if (sessionVersion != _sessionVersion) return _sessionChanged();
    if (response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (sessionVersion != _sessionVersion) return _sessionChanged();
      try {
        response = await doRequest();
      } catch (_) {}
    }

    if (sessionVersion != _sessionVersion) return _sessionChanged();
    if (response.statusCode == 401 && recoverSession) {
      // A delayed 401 can arrive after another request already rotated tokens.
      // Reuse that token instead of consuming another refresh-token rotation.
      var canRetry = _token != null && sentToken != _token;
      if (!canRetry) {
        if (_refreshToken == null || _refreshToken!.isEmpty) {
          await loadRefreshToken();
        }
        if (sessionVersion != _sessionVersion) return _sessionChanged();
        if (_refreshToken != null && _refreshToken!.isNotEmpty) {
          final refreshed = await _refreshAccessToken();
          if (sessionVersion != _sessionVersion) return _sessionChanged();
          canRetry = refreshed.success;
          if (!canRetry) {
            if (refreshed.isUnauthorized || refreshed.statusCode == 403) {
              onForceLogout?.call();
            }
            return refreshed;
          }
        }
      }
      if (canRetry) {
        try {
          response = await doRequest();
        } on TimeoutException {
          return ApiResponse(
            success: false,
            message: AppStrings.current.networkTimeoutMessage,
          );
        } catch (_) {
          return ApiResponse(
            success: false,
            message: AppStrings.current.networkOfflineMessage,
          );
        }
      }
      if (sessionVersion != _sessionVersion) return _sessionChanged();
      if (response.statusCode == 401) onForceLogout?.call();
    }
    return _handleResponse(response);
  }

  ApiResponse _sessionChanged() => ApiResponse(
    success: false,
    message: AppStrings.current.tr(
      'Session changed. Please try again.',
      'Sesi telah berubah. Silakan coba lagi.',
    ),
  );

  /// Single-flight refresh: concurrent callers share one in-flight refresh.
  Future<ApiResponse> _refreshAccessToken() {
    if (_refreshInFlight != null) return _refreshInFlight!;
    late final Future<ApiResponse> future;
    future = _doRefresh().whenComplete(() {
      if (identical(_refreshInFlight, future)) _refreshInFlight = null;
    });
    _refreshInFlight = future;
    return future;
  }

  Future<ApiResponse> _doRefresh() async {
    final sessionVersion = _sessionVersion;
    try {
      final resp = await _client
          .post(
            _buildUri('auth/refresh'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Accept-Language': _languageCode,
            },
            body: jsonEncode({'refresh_token': _refreshToken}),
          )
          .timeout(_timeout);
      if (sessionVersion != _sessionVersion) return _sessionChanged();
      final result = await _handleResponse(resp);
      if (!result.success) return result;
      final data = result.payload;
      if (data is Map &&
          data['access_token'] is String &&
          (data['access_token'] as String).isNotEmpty &&
          (data['refresh_token'] == null || data['refresh_token'] is String)) {
        if (sessionVersion != _sessionVersion) return _sessionChanged();
        // Rotation keeps the same account/cache scope, unlike setToken(login).
        _token = data['access_token'] as String;
        _refreshToken = data['refresh_token'] as String? ?? _refreshToken;
        final writing = Future.wait([
          SessionStorage.write('auth_token', _token),
          SessionStorage.write('refresh_token', _refreshToken),
        ]);
        await writing;
        if (sessionVersion != _sessionVersion) return _sessionChanged();
        return result;
      }
    } catch (_) {}
    return ApiResponse(
      success: false,
      message: AppStrings.current.tr(
        'Unable to refresh session. Please try again.',
        'Tidak dapat memperbarui sesi. Coba lagi ya.',
      ),
    );
  }

  /// Ambang payload yang layak di-decode di isolate lain.
  ///
  /// `compute` spawns isolate baru untuk setiap panggilan dan harus menyalin
  /// body string ke sana, jadi biaya tetapnya beberapa milidetik. Sebagian
  /// besar respons app ini kecil (auth/me, unread-count, wallet, toggle like/
  /// follow/bookmark, progress) - di bawah ambang ini jsonDecode inline justru
  /// lebih cepat. Payload besar seperti feed /reader/fyp dan daftar halaman
  /// episode (puluhan-ratusan KB) tetap masuk isolate supaya UI frame tidak
  /// tersendat.
  Future<ApiResponse> _handleResponse(http.Response response) async {
    final statusCode = response.statusCode;

    // Note: 401 handling (refresh → retry → force-logout) lives in _send so we
    // don't force-logout before a refresh attempt. Multipart uploads call this
    // directly; an expired token there surfaces as a normal 401 ApiResponse.

    try {
      final body = response.body;
      final data = jsonDecode(body);

      if (statusCode >= 200 && statusCode < 300) {
        final rawMsg = data is Map ? (data['message'] ?? 'Success').toString() : 'Success';
        return ApiResponse(
          success: true,
          data: data,
          message: AppStrings.translateServerMessage(rawMsg, _languageCode),
          statusCode: statusCode,
        );
      } else {
        // `errors` bisa datang sebagai String dari beberapa handler lama;
        // cast implisit ke Map akan melempar TypeError dan menutupi pesan asli.
        final rawErrors = data is Map ? data['errors'] : null;
        final rawMsg = data is Map
            ? (data['message'] ?? 'Request failed').toString()
            : 'Request failed';
        return ApiResponse(
          success: false,
          data: data,
          message: AppStrings.translateServerMessage(rawMsg, _languageCode),
          statusCode: statusCode,
          errors: rawErrors is Map<String, dynamic>
              ? rawErrors
              : rawErrors == null
              ? null
              : {'message': rawErrors},
        );
      }
    } catch (e) {
      return ApiResponse(
        success: false,
        message: 'Failed to parse response',
        statusCode: statusCode,
      );
    }
  }
}

/// Internal cache entry for pre-signed image URLs.
class ApiResponse {
  final bool success;
  final dynamic data;
  final String message;
  final int? statusCode;
  final Map<String, dynamic>? errors;

  ApiResponse({
    required this.success,
    this.data,
    required this.message,
    this.statusCode,
    this.errors,
  });

  /// Backend membungkus semua respons sebagai {success, message, data: ...}.
  /// [data] menyimpan envelope utuh; [payload] adalah isi `data` - Map, List,
  /// atau apa pun yang dikirim server. Pakai [payload] untuk membaca field
  /// hasil, dan [data] kalau butuh envelope (mis. `data['meta']`).
  dynamic get payload {
    if (data is Map && (data as Map).containsKey('data')) {
      return (data as Map)['data'];
    }
    return data;
  }

  bool get isUnauthorized => statusCode == 401;
  bool get isValidationError => statusCode == 422;
  bool get isNotFound => statusCode == 404;
  bool get isServerError => statusCode != null && statusCode! >= 500;
}
