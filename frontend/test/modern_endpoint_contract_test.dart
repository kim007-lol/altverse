import 'dart:convert';
import 'dart:io';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/author/screens/modern_studio_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  late HttpServer server;
  late ApiService session;
  late Future<void> Function(HttpRequest, dynamic) handler;
  late Map<String, dynamic> fixture;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=http://127.0.0.1:${server.port}/api/v1',
    );
    session = ApiService();
    await session.clearToken();
    await session.setToken('test-author');
    fixture =
        (jsonDecode(
                  File(
                    '../contracts/modern-studio-fixture.json',
                  ).readAsStringSync(),
                )
                as Map)
            .cast<String, dynamic>();
    server.listen((req) async {
      final text = await utf8.decoder.bind(req).join();
      await handler(req, text.isEmpty ? null : jsonDecode(text));
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await session.clearToken();
    dotenv.clean();
  });
  Future<void> reply(HttpRequest req, dynamic data, {int status = 200}) async {
    req.response.statusCode = status;
    req.response.headers.contentType = ContentType.json;
    req.response.write(
      jsonEncode({
        'success': status < 400,
        'message': status < 400 ? 'OK' : 'Konflik',
        'data': data,
      }),
    );
    await req.response.close();
  }

  test(
    'real Modern author adapter consumes Go envelope and exact revision and atomic clone payloads',
    () async {
      final calls = <String>[];
      var revision = 7;
      handler = (req, body) async {
        expect(req.headers.value('authorization'), 'Bearer test-author');
        calls.add('${req.method} ${req.uri.path}');
        if (req.uri.path.endsWith('/publish')) {
          expect(body, {'expected_revision': 8});
          await reply(req, {});
          return;
        }
        if (req.uri.path.endsWith('/duplicate')) {
          expect(body, {'mode': 'continuation', 'title': 'Lanjutan'});
          await reply(req, {
            'episode_id': 99,
            'series_id': 3,
            'episode_number': 2,
            'studio': {
              'document': fixture,
              'revision': 0,
              'published_revision': 0,
            },
          });
          return;
        }
        if (req.method == 'PUT') {
          expect(body, {'document': fixture, 'expected_revision': 7});
          revision++;
        }
        await reply(req, {
          'document': fixture,
          'revision': revision,
          'published_revision': 5,
        });
      };
      final api = LiveModernStudioApi();
      final load = await api.load(8);
      expect(load.payload['document'], fixture);
      expect(load.payload['revision'], 7);
      final save = await api.save(8, fixture, 7);
      expect(save.payload['revision'], 8);
      expect(save.payload['published_revision'], 5);
      expect((await api.publish(8, 8)).success, isTrue);
      final clone = await api.duplicate(8, 'continuation', 'Lanjutan');
      expect(clone.payload['episode_id'], 99);
      expect(clone.payload['studio']['document'], fixture);
      expect(calls, [
        'GET /api/v1/author/episodes/8/modern-studio',
        'PUT /api/v1/author/episodes/8/modern-studio',
        'POST /api/v1/author/episodes/8/publish',
        'POST /api/v1/author/episodes/8/modern-studio/duplicate',
      ]);
    },
  );
  test(
    'real adapter preserves conflict status and does not fall back to legacy series writes',
    () async {
      var requests = 0;
      handler = (req, body) async {
        requests++;
        expect(req.uri.path, '/api/v1/author/episodes/8/modern-studio');
        expect(body['expected_revision'], 3);
        await reply(req, {'revision': 4}, status: 409);
      };
      final response = await LiveModernStudioApi().save(8, fixture, 3);
      expect(response.success, false);
      expect(response.statusCode, 409);
      expect(requests, 1);
    },
  );
  test(
    'reader HTTP contract keeps episode PIN, canonical response and graph effects revision',
    () async {
      final flow = {
        'scene_id': 'decision',
        'message_index': 0,
        'points': 1,
        'finished': false,
        'ending_id': '',
        'pending_target': null,
        'responses': <dynamic>[],
        'history': [
          {'text': 'Ready?', 'sender': 'leo'},
        ],
        'choices': {'decision': 0},
        'gate_accepted': ['mail'],
        'apps': {
          'opened_notes': ['note1'],
          'written_notes': <dynamic>[],
          'posts': <dynamic>[],
          'sent_mail': <dynamic>[],
        },
        'reader_name': 'Mira',
      };
      handler = (req, body) async {
        if (req.uri.path.endsWith('/verify-passcode')) {
          expect(body, {'passcode': '1700', 'episode_id': 8});
          await reply(req, {'valid': true});
        } else if (req.uri.path.endsWith('/au-progress')) {
          expect(req.uri.queryParameters['by'], 'id');
          if (req.method == 'PUT') {
            expect(body['revision'], 5);
            expect(body['flow_state'], flow);
          }
          await reply(req, {
            'au_state': {
              'mode': 'modern',
              'revision': 5,
              'flow_state': flow,
              'pin_unlocked': true,
              'phone_screen': 'chat',
            },
          });
        } else {
          await reply(req, {
            'modern_document': fixture,
            'revision': 5,
            'published_revision': 5,
          });
        }
      };
      final pin = await ApiService.post(
        ApiEndpoints.verifyPasscode(3),
        body: {'passcode': '1700', 'episode_id': 8},
      );
      expect(pin.payload['valid'], true);
      final saved = await ApiService.put(
        ApiEndpoints.modernProgressById(3, 8),
        body: {
          'mode': 'modern',
          'revision': 5,
          'flow_state': flow,
          'pin_unlocked': true,
          'phone_screen': 'chat',
        },
      );
      expect(saved.success, true);
      final loaded = await ApiService.get(
        ApiEndpoints.modernProgressById(3, 8),
        forceRefresh: true,
      );
      expect(loaded.payload['au_state']['flow_state'], flow);
      final read = await ApiService.get(
        'reader/series/3/episodes/8',
        forceRefresh: true,
      );
      expect(read.payload['modern_document'], fixture);
    },
  );
  test(
    'series templates use checked real GET PUT envelope without episode settings fallback',
    () async {
      final templates = [
        {
          'id': 't1',
          'name': 'Chat malam',
          'panel': {
            'mode': 'chat',
            'skin': 'imessage_glass',
            'doc_json': {'messages': []},
          },
        },
      ];
      handler = (req, body) async {
        expect(req.uri.path, '/api/v1/author/series/3/classic-templates');
        if (req.method == 'PUT') expect(body, {'templates': templates});
        await reply(req, {'templates': templates});
      };
      final saved = await ApiService.put(
        'author/series/3/classic-templates',
        body: {'templates': templates},
      );
      expect(saved.success, true);
      final loaded = await ApiService.get(
        'author/series/3/classic-templates',
        forceRefresh: true,
      );
      expect(loaded.payload['templates'], templates);
    },
  );
}
