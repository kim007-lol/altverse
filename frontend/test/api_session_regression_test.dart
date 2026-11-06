import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Only a loopback HTTP stub is used; no backend or database is contacted.
  HttpOverrides.global = null;
  late HttpServer server;
  late Future<void> Function(HttpRequest) handle;
  late ApiService api;
  var forcedLogouts = 0;

  Future<void> reply(
    HttpRequest req,
    int status, [
    Map<String, dynamic>? payload,
  ]) async {
    req.response.statusCode = status;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode({'message': 'Stub', 'data': payload ?? {}}));
    await req.response.close();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=http://127.0.0.1:${server.port}/api/v1',
    );
    api = ApiService();
    await api.clearToken();
    await api.setToken('stub-access');
    await api.setRefreshToken('stub-refresh');
    forcedLogouts = 0;
    ApiService.onForceLogout = () {
      forcedLogouts++;
    };
    server.listen((req) async {
      await req.drain<void>();
      await handle(req);
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await api.clearToken();
    ApiService.onForceLogout = null;
    dotenv.clean();
  });

  test('publication refreshes reader feed and search caches', () async {
    var version = 1;
    handle = (req) async {
      if (req.method == 'POST') version = 2;
      await reply(req, 200, {'version': version});
    };
    await ApiService.get('reader/fyp');
    await ApiService.get('reader/search');
    await ApiService.post('author/episodes/2/publish', body: {});
    expect((await ApiService.get('reader/fyp')).payload['version'], 2);
    expect((await ApiService.get('reader/search')).payload['version'], 2);
  });

  test('old GET cannot repopulate cache after a content mutation', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    var reads = 0;
    handle = (req) async {
      if (req.method == 'GET' && ++reads == 1) {
        started.complete();
        await release.future;
        await reply(req, 200, {'version': 1});
      } else {
        await reply(req, 200, {'version': 2});
      }
    };
    final old = ApiService.get('reader/series/2');
    await started.future;
    await ApiService.patch('author/episodes/2', body: {'title': 'New'});
    release.complete();
    await old;
    expect((await ApiService.get('reader/series/2')).payload['version'], 2);
  });

  test('multipart save invalidates GET started during upload', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    var version = 1;
    handle = (req) async {
      if (req.method == 'POST') {
        started.complete();
        await release.future;
        version = 2;
      }
      await reply(req, 200, {'version': version});
    };
    final upload = ApiService.multipart(
      'author/series/7',
      fields: {'title': 'New'},
    );
    await started.future;
    await ApiService.get('reader/fyp');
    release.complete();
    await upload;
    expect((await ApiService.get('reader/fyp')).payload['version'], 2);
  });

  test('explicit auth profile fetch bypasses cached balance', () async {
    var coins = 100;
    handle = (req) => reply(req, 200, {'coins': coins});
    await ApiService.get('auth/me');
    coins = 25;
    final res = await const ApiServiceAuthApi().get('auth/me');
    expect(res.payload['coins'], 25);
  });

  test('refresh outage does not destroy credentials', () async {
    handle = (req) =>
        reply(req, req.uri.path.endsWith('/auth/refresh') ? 503 : 401);
    final res = await ApiService.get('wallet');
    expect(forcedLogouts, 0);
    expect(res.statusCode, 503);
    expect(api.token, 'stub-access');
  });

  test('a retried 401 terminates the invalid session once', () async {
    handle = (req) => req.uri.path.endsWith('/auth/refresh')
        ? reply(req, 200, {
            'access_token': 'stub-new',
            'refresh_token': 'stub-new-refresh',
          })
        : reply(req, 401);
    final res = await ApiService.get('wallet');
    expect(res.statusCode, 401);
    expect(forcedLogouts, 1);
  });

  test(
    'invalid login credentials must not refresh another saved session',
    () async {
      var refreshes = 0;
      handle = (req) {
        if (req.uri.path.endsWith('/auth/refresh')) refreshes++;
        return reply(req, 401);
      };
      await ApiService.post(
        'auth/login',
        body: {'email': 'x@example.test', 'password': 'wrong'},
      );
      expect(refreshes, 0);
      expect(forcedLogouts, 0);
    },
  );

  test('late old-session GET cannot populate the new account cache', () async {
    final started = Completer<void>();
    final release = Completer<void>();
    handle = (req) async {
      started.complete();
      await release.future;
      await reply(req, 200, {'owner': 'previous-account'});
    };
    final pending = ApiService.get('wallet');
    await started.future;
    await api.clearToken();
    await api.setToken('another-account');
    release.complete();
    await pending;
    expect(ApiService.getCached('wallet'), isNull);
  });

  test(
    'late refresh cannot replace credentials after logout and login',
    () async {
      final refreshing = Completer<void>();
      final release = Completer<void>();
      handle = (req) async {
        if (req.uri.path.endsWith('/auth/refresh')) {
          refreshing.complete();
          await release.future;
          await reply(req, 200, {
            'access_token': 'old-rotated',
            'refresh_token': 'old-refresh',
          });
        } else {
          await reply(req, 401);
        }
      };
      final pending = ApiService.get('wallet');
      await refreshing.future;
      await api.clearToken();
      await api.setToken('another-account');
      await api.setRefreshToken('another-refresh');
      release.complete();
      await pending;
      expect(api.token, 'another-account');
      expect(forcedLogouts, 0);
    },
  );

  test(
    'identical GETs share a request and reuse successful page cache',
    () async {
      var requests = 0;
      handle = (req) {
        requests++;
        return reply(req, 200, {'items': []});
      };
      await Future.wait([
        ApiService.get('reader/history'),
        ApiService.get('reader/history'),
      ]);
      await ApiService.get('reader/history');
      expect(requests, 1);
      expect(ApiService.getCached('reader/history'), isNotNull);
    },
  );
}
