import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/websocket_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('existing session moves from preferences to secure storage', () async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'old-access',
      'refresh_token': 'old-refresh',
    });
    const secure = FlutterSecureStorage();
    final api = ApiService();
    await api.loadToken();
    await api.loadRefreshToken();
    final prefs = await SharedPreferences.getInstance();

    expect(api.token, 'old-access');
    expect(await secure.read(key: 'auth_token'), 'old-access');
    expect(await secure.read(key: 'refresh_token'), 'old-refresh');
    expect(prefs.containsKey('auth_token'), isFalse);
    expect(prefs.containsKey('refresh_token'), isFalse);

    await api.clearToken();
    expect(await secure.read(key: 'auth_token'), isNull);
    expect(await secure.read(key: 'refresh_token'), isNull);
    expect(api.token, isNull);
  });

  test('socket attempts use distinct one-time tickets, never JWT URLs', () async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://api.fixture.test/api/v1/');
    final api = ApiService();
    await api.setToken('fixture-bearer');
    var requests = 0;
    ApiService.setClientForTesting(MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.path, '/api/v1/ws/ticket');
      expect(req.headers['authorization'], 'Bearer fixture-bearer');
      return http.Response('{"data":{"ticket":"ticket-${++requests}"}}', 201);
    }));
    addTearDown(() async {
      ApiService.setClientForTesting(null);
      dotenv.clean();
      await api.clearToken();
    });

    const ws = WebSocketService();
    final first = await ws.issueConnectionUri();
    final second = await ws.issueConnectionUri();
    expect(first.toString(), 'wss://api.fixture.test/ws?ticket=ticket-1');
    expect(second.toString(), 'wss://api.fixture.test/ws?ticket=ticket-2');
  });
}
