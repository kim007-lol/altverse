import 'dart:convert';
import 'dart:io';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/author/ai/ai_studio_client.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://ai-fixture.test/api/v1');
    await ApiService().setToken('fixture-author');
  });
  tearDown(() async {
    ApiService.setClientForTesting(null);
    await ApiService().clearToken();
    dotenv.clean();
  });
  test(
    'AI retry retains request id and routes private attachments separately',
    () async {
      final calls = <http.Request>[];
      var posts = 0;
      ApiService.setClientForTesting(
        MockClient((request) async {
          calls.add(request);
          if (request.url.path.endsWith('/ai/chat') && posts++ == 0) {
            return http.Response('{}', 503);
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'job': {'id': 'fixture-job', 'status': 'queued'},
                'attachment': {'id': 'private-1'},
              },
            }),
            202,
          );
        }),
      );
      final api = LiveAiStudioApi();
      final response = await api.start(103, 'chat', {
        'request_id': 'durable-fixture-request',
        'message': 'Lanjutkan',
      });
      expect(response.success, isTrue);
      expect(calls, hasLength(2));
      expect(
        jsonDecode(calls[0].body)['request_id'],
        jsonDecode(calls[1].body)['request_id'],
      );
      final file = File(
        '${Directory.systemTemp.path}/ai-private-fixture-${DateTime.now().microsecondsSinceEpoch}.png',
      );
      try {
        await file.writeAsBytes([137, 80, 78, 71]);
        await api.attachment(103, file, 'private-request');
        expect(
          calls.last.url.path,
          '/api/v1/author/episodes/103/ai/attachments',
        );
        expect(calls.last.headers['Authorization'], 'Bearer fixture-author');
        expect(
          utf8.decode(calls.last.bodyBytes, allowMalformed: true),
          contains('private-request'),
        );
        expect(
          calls.any((c) => c.url.path.endsWith('/uploads/media')),
          isFalse,
        );
      } finally {
        if (await file.exists()) await file.delete();
      }
    },
  );
  test(
    'durable local job pointers isolate author, series and episode',
    () async {
      final a = AiPendingJobStore('7', 10, 103),
          b = AiPendingJobStore('7', 11, 103),
          c = AiPendingJobStore('8', 10, 103);
      await a.save(requestId: 'request', action: 'prepare', jobId: 'job');
      expect((await a.load())?['job_id'], 'job');
      expect(await b.load(), isNull);
      expect(await c.load(), isNull);
      await a.clear();
      expect(await a.load(), isNull);
    },
  );
  test(
    'job recovery resolves encoded request identity within its episode',
    () async {
      Uri? called;
      ApiService.setClientForTesting(
        MockClient((request) async {
          called = request.url;
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'job': {'id': 'recovered', 'status': 'succeeded'},
              },
            }),
            200,
          );
        }),
      );
      final response = await LiveAiStudioApi().jobByRequest(
        103,
        'request:private',
      );
      expect(response.success, true);
      expect(called!.pathSegments.last, 'request:private');
      expect(
        called!.pathSegments.take(called!.pathSegments.length - 1).join('/'),
        'api/v1/author/episodes/103/ai/jobs/by-request',
      );
    },
  );
  test(
    'uncertain private uploads reuse identity until the file or account changes',
    () async {
      final ids = AiAttachmentRequestIds();
      final file = File(
        '${Directory.systemTemp.path}/ai-upload-identity-${DateTime.now().microsecondsSinceEpoch}.png',
      );
      try {
        await file.writeAsBytes([137, 80, 78, 71]);
        final first = await ids.forFile(file);
        expect(await ids.forFile(File(file.path)), first);
        await file.setLastModified(
          DateTime.now().add(const Duration(seconds: 2)),
        );
        final changed = await ids.forFile(file);
        expect(changed, isNot(first));
        ids.clear();
        expect(await ids.forFile(file), isNot(changed));
      } finally {
        if (await file.exists()) await file.delete();
      }
    },
  );
  test(
    'expired private upload receipts release their previous request identity',
    () async {
      final ids = AiAttachmentRequestIds();
      final file = File(
        '${Directory.systemTemp.path}/ai-expired-identity-${DateTime.now().microsecondsSinceEpoch}.png',
      );
      try {
        await file.writeAsBytes([137, 80, 78, 71]);
        final first = await ids.forFile(file);
        ids.rememberExpiry(
          first,
          DateTime.now().subtract(const Duration(seconds: 1)),
        );
        expect(await ids.forFile(file), isNot(first));
      } finally {
        if (await file.exists()) await file.delete();
      }
    },
  );
}
