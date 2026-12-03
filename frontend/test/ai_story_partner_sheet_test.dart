// Widget integration fixtures use no real model, provider key or payment.
import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/author/ai/ai_studio_client.dart';
import 'package:au_reader/features/author/ai/ai_studio_models.dart';
import 'package:au_reader/features/author/widgets/ai_story_partner_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:file_picker/file_picker.dart';

class FixtureAiFilePicker extends FilePicker {
  FixtureAiFilePicker({this.path, this.fails = false});
  final String? path;
  final bool fails;
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    if (fails) throw StateError('Permission denied');
    return FilePickerResult([
      PlatformFile(name: 'source.png', path: path, size: 4),
    ]);
  }
}

class FixtureAiApi extends Fake implements AiStudioApi {
  FixtureAiApi() {
    data = aiMap(
      jsonDecode(
        File('../contracts/ai-studio-fixture.json').readAsStringSync(),
      ),
    );
    data['session'] = {
      ...aiMap(data['session']),
      'blueprint': aiCopy(aiMap(data['blueprint'])),
    };
  }
  late Map<String, dynamic> data;
  final calls = <String>[];
  Map<String, dynamic>? lastBody;
  bool keepRunning = false;
  Map<String, dynamic>? resultOverride;
  String? jobFailureCode;
  String lastAction = '';
  Completer<ApiResponse>? applyGate;
  final startBodies = <Map<String, dynamic>>[];
  ApiResponse? startFailure, lookupResponse;
  ApiResponse ok(dynamic value) =>
      ApiResponse(success: true, message: 'Fixture', data: value);
  @override
  Future<ApiResponse> state(int id) async {
    calls.add('state');
    return ok(aiCopy(data));
  }

  @override
  Future<ApiResponse> memory(int id) async => ok({'memory': data['memory']});
  @override
  Future<ApiResponse> saveMemory(int id, Map<String, dynamic> body) async {
    calls.add('memory');
    lastBody = body;
    data['memory'] = {
      ...aiMap(data['memory']),
      'story_bible': body['story_bible'],
      'revision': 5,
    };
    return ok({'memory': data['memory']});
  }

  @override
  Future<ApiResponse> blueprint(int id, Map<String, dynamic> body) async {
    calls.add('blueprint');
    lastBody = body;
    data['session'] = {
      ...aiMap(data['session']),
      'blueprint': body['blueprint'],
      'revision': 2,
    };
    return ok({'session': data['session']});
  }

  @override
  Future<ApiResponse> start(
    int id,
    String action,
    Map<String, dynamic> body,
  ) async {
    calls.add(action);
    lastAction = action;
    lastBody = body;
    startBodies.add(aiCopy(body));
    if (startFailure != null) return startFailure!;
    return ok({
      'job': {'id': 'fixture-job', 'status': 'queued'},
    });
  }

  @override
  Future<ApiResponse> jobByRequest(int id, String requestId) async {
    calls.add('lookup:$requestId');
    return lookupResponse ??
        ApiResponse(success: false, message: 'Offline', statusCode: 503);
  }

  @override
  Future<ApiResponse> job(int id, String job) async {
    calls.add('poll');
    if (jobFailureCode != null) {
      return ok({
        'job': {
          'id': job,
          'status': 'failed',
          'error_code': jobFailureCode,
          'message': '',
        },
      });
    }
    if (keepRunning) {
      return ok({
        'job': {'id': job, 'status': 'running'},
      });
    }
    if (resultOverride != null) {
      return ok({
        'job': {'id': job, 'status': 'succeeded', 'result': resultOverride},
      });
    }
    if (lastAction == 'digest') {
      return ok({
        'job': {
          'id': job,
          'status': 'succeeded',
          'result': {
            'source_episode_id': 102,
            'source_hash': 'fixture-source-v1',
            'summary': 'Ringkasan OCR fixture',
            'tail_text': 'Telepon berdering',
            'quality': 'partial',
            'detected_characters': ['Laras'],
            'confirmed': false,
          },
        },
      });
    }
    data['session'] = {
      ...aiMap(data['session']),
      'proposal': {
        'id': 'proposal-1',
        'summary': 'Proposal fixture yang harus diperiksa',
        'kind': 'modern',
        'insert_mode': 'append',
        'content': {
          'scenes': [
            {'text': 'Dialog hasil fixture'},
          ],
        },
      },
    };
    return ok({
      'job': {'id': job, 'status': 'succeeded', 'result': {}},
    });
  }

  @override
  Future<ApiResponse> apply(int id, Map<String, dynamic> body) async {
    calls.add('apply');
    lastBody = body;
    data['canvas'] = {
      ...aiMap(data['canvas']),
      'fingerprint': 'applied-fixture',
      'revision': 3,
    };
    return applyGate?.future ??
        Future.value(
          ok({'applied': true, 'undo_id': 'undo-1', 'state': aiCopy(data)}),
        );
  }

  @override
  Future<ApiResponse> cancel(int id, String job) async {
    calls.add('cancel');
    aiMap(data['session']).remove('active_job');
    return ok({
      'job': {'id': job, 'status': 'cancelled'},
    });
  }

  @override
  Future<ApiResponse> recap(int id, Map<String, dynamic> body) async {
    calls.add('recap');
    lastBody = body;
    return ok({'memory': data['memory']});
  }

  @override
  Future<ApiResponse> undo(int id, Map<String, dynamic> body) async {
    calls.add('undo');
    lastBody = body;
    data['canvas'] = {
      ...aiMap(data['canvas']),
      'fingerprint': 'fixture-restored',
      'revision': 4,
    };
    data['session'] = {
      ...aiMap(data['session']),
      'last_apply': null,
      'stage': 'blueprint_ready',
    };
    return ok({'undone': true, 'state': aiCopy(data)});
  }
}

class FixtureAiAuth extends AuthProvider {
  int actor = 7;
  @override
  Map<String, dynamic>? get user => {'id': actor};
  void changeAccount() {
    actor = 8;
    notifyListeners();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.setLanguageCode('id');
  });
  tearDown(() => ApiService.setLanguageCode('en'));
  Future<void> pumpSheet(
    WidgetTester tester,
    FixtureAiApi api, {
    int tab = 0,
    bool Function()? current,
    Future<bool> Function(AiStudioState)? adopt,
    double width = 700,
    String? target,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    bool sourceOnly = false,
    String? locale,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale ?? ApiService.languageCode),
        supportedLocales: const [Locale('en'), Locale('id')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: AiStoryPartnerSheet(
            seriesId: 10,
            episodeId: 103,
            accountId: '7',
            api: api,
            initialTab: tab,
            isCanvasCurrent: current,
            onDraftChanged: adopt,
            inlineTargetId: target,
            sourceOnly: sourceOnly,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> reveal(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      250,
      scrollable: find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> revealKey(
    WidgetTester tester,
    String key, {
    double delta = 250,
  }) async {
    await tester.scrollUntilVisible(
      find.byKey(ValueKey(key)),
      delta,
      scrollable: find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'provider-disabled state still saves author-controlled series memory',
    (tester) async {
      final api = FixtureAiApi();
      api.data['capabilities'] = {
        'enabled': true,
        'configured': false,
        'can_generate': false,
      };
      await pumpSheet(tester, api);
      expect(find.textContaining('belum dikonfigurasi'), findsOneWidget);
      await reveal(tester, 'Kirim diskusi');
      expect(
        tester
            .widget<ButtonStyleButton>(
              find
                  .ancestor(
                    of: find.text('Kirim diskusi'),
                    matching: find.byWidgetPredicate(
                      (widget) => widget is ButtonStyleButton,
                    ),
                  )
                  .first,
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Ingatan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Premis cerita'),
        'Premis yang dikoreksi author',
      );
      await reveal(tester, 'Simpan ingatan seri');
      await tester.tap(find.text('Simpan ingatan seri'));
      await tester.pumpAndSettle();
      expect(api.lastBody?['expected_memory_revision'], 4);
      expect(
        aiMap(api.lastBody?['story_bible'])['premise'],
        'Premis yang dikoreksi author',
      );
      expect(api.calls.contains('prepare'), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'blueprint approval and proposal generation remain separate from CAS apply',
    (tester) async {
      final api = FixtureAiApi();
      var adoptions = 0;
      await pumpSheet(
        tester,
        api,
        tab: 1,
        adopt: (state) async {
          adoptions++;
          expect(state.fingerprint, 'applied-fixture');
          return true;
        },
      );
      await reveal(tester, 'Buat draf dari rencana');
      await tester.tap(find.text('Buat draf dari rencana'));
      await tester.pumpAndSettle();
      expect(api.calls.contains('apply'), isFalse);
      expect(api.calls.contains('prepare'), isTrue);
      await reveal(tester, 'Dialog hasil fixture');
      expect(find.text('Dialog hasil fixture'), findsOneWidget);
      await reveal(tester, 'Tinjau dan terapkan ke draf');
      await tester.tap(find.text('Tinjau dan terapkan ke draf'));
      await tester.pumpAndSettle();
      expect(api.calls.contains('apply'), isFalse);
      await tester.tap(find.text('Terapkan draf'));
      await tester.pumpAndSettle();
      expect(api.lastBody?['proposal_id'], 'proposal-1');
      expect(api.lastBody?['expected_canvas_fingerprint'], 'fixture-canvas-v1');
      expect(adoptions, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('a newer local draft disables applying an old proposal', (
    tester,
  ) async {
    final api = FixtureAiApi();
    aiMap(api.data['session']);
    api.data['session'] = {
      ...aiMap(api.data['session']),
      'proposal': {'id': 'old', 'summary': 'Hasil lama', 'content': {}},
    };
    await pumpSheet(tester, api, tab: 1, current: () => false);
    await reveal(tester, 'Tinjau dan terapkan ke draf');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Tinjau dan terapkan ke draf'),
          )
          .onPressed,
      isNull,
    );
    expect(api.calls.contains('apply'), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'reopening resumes a durable job and explicit cancel stops polling',
    (tester) async {
      final api = FixtureAiApi()..keepRunning = true;
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'active_job': {
          'id': 'fixture-resumed',
          'status': 'running',
          'action': 'generate',
        },
      };
      await pumpSheet(tester, api);
      expect(api.calls.contains('poll'), isTrue);
      expect(find.text('Batalkan pekerjaan'), findsOneWidget);
      await tester.tap(find.text('Batalkan pekerjaan'));
      await tester.pumpAndSettle();
      expect(api.calls.contains('cancel'), isTrue);
      final count = api.calls.where((call) => call == 'poll').length;
      await tester.pump(const Duration(seconds: 5));
      expect(api.calls.where((call) => call == 'poll').length, count);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'an apply reply cannot replace edits made while the request was in flight',
    (tester) async {
      var current = true, adopted = false;
      final api = FixtureAiApi()..applyGate = Completer<ApiResponse>();
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'proposal': {
          'id': 'proposal-late',
          'summary': 'Proposal fixture',
          'content': {},
        },
      };
      await pumpSheet(
        tester,
        api,
        tab: 1,
        current: () => current,
        adopt: (_) async {
          adopted = true;
          return true;
        },
      );
      await reveal(tester, 'Tinjau dan terapkan ke draf');
      await tester.tap(find.text('Tinjau dan terapkan ke draf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terapkan draf'));
      await tester.pump();
      current = false;
      api.applyGate!.complete(
        api.ok({'applied': true, 'state': aiCopy(api.data)}),
      );
      await tester.pumpAndSettle();
      expect(adopted, isFalse);
      expect(
        find.textContaining('Edit lokal Anda dipertahankan'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'changing account clears private series memory and disables writes',
    (tester) async {
      final api = FixtureAiApi(), auth = FixtureAiAuth();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: Scaffold(
              body: AiStoryPartnerSheet(
                seriesId: 10,
                episodeId: 103,
                api: api,
                initialTab: 2,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Laras menemukan catatan lama'), findsOneWidget);
      auth.changeAccount();
      await tester.pumpAndSettle();
      expect(find.textContaining('Akun berubah'), findsOneWidget);
      expect(find.text('Laras menemukan catatan lama'), findsNothing);
      expect(api.calls.contains('memory'), isFalse);
      await tester.pumpWidget(const SizedBox());
      auth.dispose();
    },
  );

  testWidgets('partial OCR requires explicit review before recap is saved', (
    tester,
  ) async {
    final api = FixtureAiApi();
    await pumpSheet(tester, api);
    await tester.tap(find.text('Pelajari episode foto atau tautan'));
    await tester.pumpAndSettle();
    await reveal(tester, 'Pindai sumber / screenshot');
    await tester.tap(find.text('Pindai sumber / screenshot'));
    await tester.pumpAndSettle();
    await reveal(tester, 'Kualitas ekstraksi: partial • Belum dikonfirmasi');
    expect(api.calls.contains('recap'), isFalse);
    await reveal(tester, 'Saya sudah periksa, simpan ringkasan');
    await tester.tap(find.text('Saya sudah periksa, simpan ringkasan'));
    await tester.pumpAndSettle();
    expect(api.lastBody?['expected_source_hash'], 'fixture-source-v1');
    expect(api.lastBody?['confirmed'], isTrue);
    expect(api.lastBody?['source_episode_id'], 102);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('server undo uses the applied fingerprint and does not publish', (
    tester,
  ) async {
    final api = FixtureAiApi();
    var adopted = false;
    api.data['canvas'] = {
      ...aiMap(api.data['canvas']),
      'fingerprint': 'applied-version',
    };
    api.data['session'] = {
      ...aiMap(api.data['session']),
      'stage': 'applied',
      'last_apply': {'id': 'undo-fixture', 'can_undo': true},
    };
    await pumpSheet(
      tester,
      api,
      tab: 1,
      adopt: (_) async {
        adopted = true;
        return true;
      },
    );
    await reveal(tester, 'Batalkan penerapan AI terakhir');
    await tester.tap(find.text('Batalkan penerapan AI terakhir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batalkan hasil'));
    await tester.pumpAndSettle();
    expect(api.lastBody?['undo_id'], 'undo-fixture');
    expect(api.lastBody?['expected_canvas_fingerprint'], 'applied-version');
    expect(adopted, isTrue);
    expect(api.calls.contains('publish'), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'external source supports digest while native generation remains disabled',
    (tester) async {
      final api = FixtureAiApi();
      api.data['capabilities'] = {
        'enabled': true,
        'configured': true,
        'can_generate': false,
        'can_digest': true,
        'can_apply': false,
      };
      await pumpSheet(tester, api);
      await tester.tap(find.text('Pelajari episode foto atau tautan'));
      await tester.pumpAndSettle();
      await reveal(tester, 'Pindai sumber / screenshot');
      await tester.tap(find.text('Pindai sumber / screenshot'));
      await tester.pumpAndSettle();
      expect(api.calls.contains('digest'), isTrue);
      expect(api.calls.contains('chat'), isFalse);
      expect(api.calls.contains('apply'), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('manual recap works without a configured model', (tester) async {
    final api = FixtureAiApi();
    api.data['capabilities'] = {
      'enabled': false,
      'configured': false,
      'can_generate': false,
      'can_digest': false,
      'can_apply': false,
    };
    await pumpSheet(tester, api);
    await tester.tap(find.text('Pelajari episode foto atau tautan'));
    await tester.pumpAndSettle();
    await reveal(tester, 'Apa yang terjadi? Tokoh, hubungan, dan konflik');
    expect(
      tester
          .widget<TextField>(
            find.widgetWithText(
              TextField,
              'Apa yang terjadi? Tokoh, hubungan, dan konflik',
            ),
          )
          .maxLength,
      1600,
    );
    expect(
      tester
          .widget<TextField>(
            find.widgetWithText(
              TextField,
              'Berhenti pada dialog atau cliffhanger apa?',
            ),
          )
          .maxLength,
      2400,
    );
    await tester.enterText(
      find.widgetWithText(
        TextField,
        'Apa yang terjadi? Tokoh, hubungan, dan konflik',
      ),
      'Ringkasan dari author',
    );
    await reveal(tester, 'Saya sudah periksa, simpan ringkasan');
    await tester.tap(find.text('Saya sudah periksa, simpan ringkasan'));
    await tester.pumpAndSettle();
    expect(api.lastBody?['summary'], 'Ringkasan dari author');
    expect(api.lastBody?['confirmed'], true);
    expect(api.calls.contains('digest'), false);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('inline assist sends only the selected target and instruction', (
    tester,
  ) async {
    final api = FixtureAiApi();
    await pumpSheet(tester, api, target: 'scene-selected');
    await reveal(tester, 'Poles bagian terpilih');
    await tester.enterText(
      find.widgetWithText(TextField, 'Instruksi untuk bagian terpilih'),
      'Buat dialog lebih hangat',
    );
    await tester.tap(find.text('Poles bagian terpilih'));
    await tester.pumpAndSettle();
    expect(api.lastBody?['target_id'], 'scene-selected');
    expect(api.lastBody?['instruction'], 'Buat dialog lebih hangat');
    expect(api.lastAction, 'inline-assist');
    expect(api.lastBody?['insert_mode'], 'append');
    expect(api.calls.contains('apply'), false);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'configured prompt cap is visible and validates Unicode runes before sending',
    (tester) async {
      final api = FixtureAiApi();
      api.data['capabilities'] = {
        ...aiMap(api.data['capabilities']),
        'max_prompt_chars': 40,
      };
      await pumpSheet(tester, api);
      await reveal(tester, 'Kirim diskusi');
      final field = find.widgetWithText(
        TextField,
        'Ide, pertanyaan, atau arah cerita',
      );
      expect(tester.widget<TextField>(field).maxLength, 40);
      tester.widget<TextField>(field).controller!.text = List.filled(
        21,
        'e\u0301',
      ).join();
      await tester.tap(find.text('Kirim diskusi'));
      await tester.pumpAndSettle();
      expect(api.calls.contains('chat'), false);
      expect(find.textContaining('maksimal 40'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'completed jobs recover by durable request identity after lost start response',
    (tester) async {
      await AiPendingJobStore(
        '7',
        10,
        103,
      ).save(requestId: 'accepted-fast', action: 'chat');
      final api = FixtureAiApi()
        ..lookupResponse = ApiResponse(
          success: true,
          message: 'Recovered',
          data: {
            'job': {'id': 'finished-job', 'status': 'succeeded'},
          },
        );
      await pumpSheet(tester, api);
      expect(api.calls, contains('lookup:accepted-fast'));
      expect(api.calls, contains('poll'));
      expect(await AiPendingJobStore('7', 10, 103).load(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'ambiguous start retries the exact body even after server guards change',
    (tester) async {
      final api = FixtureAiApi()
        ..startFailure = ApiResponse(
          success: false,
          message: 'Offline',
          statusCode: 503,
        );
      await pumpSheet(tester, api);
      await reveal(tester, 'Kirim diskusi');
      await tester.enterText(
        find.widgetWithText(TextField, 'Ide, pertanyaan, atau arah cerita'),
        'Ide asli',
      );
      await tester.tap(find.text('Kirim diskusi'));
      await tester.pumpAndSettle();
      expect(api.startBodies, hasLength(1));
      final original = aiCopy(api.startBodies.single);
      api.data['session'] = {...aiMap(api.data['session']), 'revision': 99};
      await reveal(tester, 'Periksa permintaan sebelumnya');
      await tester.tap(find.text('Periksa permintaan sebelumnya'));
      await tester.pumpAndSettle();
      await reveal(tester, 'Kirim ulang permintaan yang sama');
      api.startFailure = null;
      await tester.tap(find.text('Kirim ulang permintaan yang sama'));
      await tester.pumpAndSettle();
      expect(api.startBodies, hasLength(2));
      expect(api.startBodies.last, original);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'unavailable request lookup retains only the pointer and blocks a new job',
    (tester) async {
      final store = AiPendingJobStore('7', 10, 103);
      await store.save(requestId: 'uncertain-restart', action: 'chat');
      final api = FixtureAiApi();
      await pumpSheet(tester, api);
      expect((await store.load())?['request_id'], 'uncertain-restart');
      await reveal(tester, 'Kirim diskusi');
      expect(
        tester
            .widget<FilledButton>(
              find
                  .ancestor(
                    of: find.text('Kirim diskusi'),
                    matching: find.byWidgetPredicate((w) => w is FilledButton),
                  )
                  .first,
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Kirim ulang permintaan yang sama'), findsNothing);
      expect(api.calls.contains('chat'), false);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'request lookup 404 after restart releases the stale pointer with guidance',
    (tester) async {
      final store = AiPendingJobStore('7', 10, 103);
      await store.save(requestId: 'not-submitted', action: 'chat');
      final api = FixtureAiApi()
        ..lookupResponse = ApiResponse(
          success: false,
          message: 'Unknown',
          statusCode: 404,
        );
      await pumpSheet(tester, api);
      expect(await store.load(), isNull);
      expect(
        find.textContaining('Permintaan sebelumnya belum ditemukan'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'file picker permission failures stay inside the sheet with guidance',
    (tester) async {
      FilePicker? previous;
      try {
        previous = FilePicker.platform;
      } catch (_) {}
      FilePicker.platform = FixtureAiFilePicker(fails: true);
      addTearDown(() {
        if (previous != null) FilePicker.platform = previous;
      });
      final api = FixtureAiApi();
      api.data['context'] = {
        ...aiMap(api.data['context']),
        'needs_recap': true,
      };
      await pumpSheet(tester, api);
      await reveal(tester, 'Screenshot privat (maks. 5)');
      await tester.tap(find.text('Screenshot privat (maks. 5)'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Screenshot belum berhasil'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('sparse current photo source selects its own recap and hash', (
    tester,
  ) async {
    final api = FixtureAiApi();
    api.data['memory'] = {...aiMap(api.data['memory']), 'episodes': []};
    api.data['context'] = {
      ...aiMap(api.data['context']),
      'needs_recap': true,
      'current_source': {
        'episode_id': 103,
        'source_hash': 'current-images-v2',
        'summary': 'Ringkasan foto lama',
        'tail_text': 'Akhir foto lama',
        'needs_recap': true,
        'has_images': true,
      },
    };
    await pumpSheet(tester, api);
    final recapField = find.widgetWithText(
      TextField,
      'Apa yang terjadi? Tokoh, hubungan, dan konflik',
    );
    expect(
      tester.widget<TextField>(recapField).controller!.text,
      'Ringkasan foto lama',
    );
    await tester.enterText(recapField, 'Ringkasan yang sudah diperiksa');
    await reveal(tester, 'Saya sudah periksa, simpan ringkasan');
    await tester.tap(find.text('Saya sudah periksa, simpan ringkasan'));
    await tester.pumpAndSettle();
    expect(api.lastBody?['source_episode_id'], 103);
    expect(api.lastBody?['expected_source_hash'], 'current-images-v2');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'legacy inline empty placement restores canonical append for review',
    (tester) async {
      final api = FixtureAiApi();
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'proposal': {
          'id': 'legacy-inline',
          'insert_mode': '',
          'summary': 'Polesan lama',
          'content': {
            'scenes': [
              {'text': 'Dialog baru'},
            ],
          },
        },
      };
      await pumpSheet(tester, api, tab: 1, target: 'scene-selected');
      await reveal(tester, 'Tinjau dan terapkan ke draf');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tinjau dan terapkan ke draf'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Tinjau dan terapkan ke draf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terapkan draf'));
      await tester.pumpAndSettle();
      expect(api.lastBody?['insert_mode'], 'append');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'current source metadata refresh preserves unsaved author recap edits',
    (tester) async {
      final api = FixtureAiApi();
      api.data['context'] = {
        ...aiMap(api.data['context']),
        'needs_recap': true,
        'current_source': {
          'episode_id': 103,
          'source_hash': 'images',
          'summary': 'Ringkasan lama',
          'needs_recap': true,
        },
      };
      await pumpSheet(tester, api);
      final field = find.widgetWithText(
        TextField,
        'Apa yang terjadi? Tokoh, hubungan, dan konflik',
      );
      await tester.enterText(field, 'Catatan baru belum disimpan');
      // A remote refresh must not overwrite the form the author is reviewing.
      await tester.tap(find.text('Ingatan'));
      await tester.pumpAndSettle();
      await reveal(tester, 'Simpan ingatan seri');
      await tester.tap(find.text('Simpan ingatan seri'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diskusi'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field).controller!.text,
        'Catatan baru belum disimpan',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'missing recap leaves discussion available and blocks generation actions',
    (tester) async {
      final api = FixtureAiApi();
      api.data['context'] = {
        ...aiMap(api.data['context']),
        'needs_recap': true,
      };
      await pumpSheet(tester, api);
      await reveal(tester, 'Kirim diskusi');
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Susun rencana'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find
                  .ancestor(
                    of: find.text('Kirim diskusi'),
                    matching: find.byWidgetPredicate((w) => w is FilledButton),
                  )
                  .first,
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Rencana episode'));
      await tester.pumpAndSettle();
      await reveal(tester, 'Buat draf dari rencana');
      expect(
        tester
            .widget<FilledButton>(
              find
                  .ancestor(
                    of: find.text('Buat draf dari rencana'),
                    matching: find.byWidgetPredicate((w) => w is FilledButton),
                  )
                  .first,
            )
            .onPressed,
        isNull,
      );
      expect(find.text('Lengkapi ringkasan sumber'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('all three tabs fit a narrow phone and preserve author review', (
    tester,
  ) async {
    final api = FixtureAiApi();
    await pumpSheet(tester, api, width: 320);
    expect(tester.takeException(), isNull);
    for (final tab in ['Rencana episode', 'Ingatan', 'Diskusi']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      await reveal(
        tester,
        tab == 'Rencana episode'
            ? 'Buat draf dari rencana'
            : tab == 'Ingatan'
            ? 'Simpan ingatan seri'
            : 'Kirim diskusi',
      );
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'AI questions and memory suggestions stay proposals until author saves',
    (tester) async {
      final api = FixtureAiApi()
        ..resultOverride = {
          'reply_text': 'Usulan diskusi',
          'clarifying_questions': ['Siapa yang menelepon Laras?'],
          'memory_proposal': {
            'story_bible': {'pinned_notes': 'Penelepon adalah teman lama'},
          },
          'context_coverage': {
            'warnings': ['Sebagian percakapan lama diringkas untuk konteks.'],
          },
        };
      await pumpSheet(tester, api);
      await reveal(tester, 'Kirim diskusi');
      await tester.enterText(
        find.widgetWithText(TextField, 'Ide, pertanyaan, atau arah cerita'),
        'Lanjutkan cerita',
      );
      await tester.tap(find.text('Kirim diskusi'));
      await tester.pumpAndSettle();
      await reveal(tester, 'Catatan paten author: Penelepon adalah teman lama');
      expect(
        find.text('Catatan paten author: Penelepon adalah teman lama'),
        findsOneWidget,
      );
      expect(find.text('• Siapa yang menelepon Laras?'), findsOneWidget);
      expect(api.calls.contains('memory'), false);
      final generationCount = api.startBodies.length;
      await reveal(tester, 'Jawab pertanyaan ini');
      await tester.tap(find.text('Jawab pertanyaan ini'));
      await tester.pumpAndSettle();
      expect(api.startBodies.length, generationCount);
      expect(
        tester
            .widget<TextField>(
              find.widgetWithText(
                TextField,
                'Ide, pertanyaan, atau arah cerita',
              ),
            )
            .controller!
            .text,
        contains('Siapa yang menelepon Laras?'),
      );
      await reveal(
        tester,
        'Cakupan konteks AI: Sebagian percakapan lama diringkas untuk konteks.',
      );
      expect(
        find.text(
          'Cakupan konteks AI: Sebagian percakapan lama diringkas untuk konteks.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'prepared Modern choice anchors restore exactly and changing the edge disables Apply',
    (tester) async {
      const sceneId = 'scene|choice:9';
      final api = FixtureAiApi();
      api.data['canvas'] = {
        ...aiMap(api.data['canvas']),
        'is_empty': false,
        'anchors': [
          {
            'id': sceneId,
            'title': 'Simpul bercabang',
            'choices': [
              {'index': 0, 'label': 'Abaikan telepon'},
              {'index': 1, 'label': 'Jawab telepon'},
            ],
          },
        ],
      };
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'proposal': {
          'id': 'proposal-choice',
          'summary': 'Pilihan tersiap',
          'content': {},
          'insert_mode': 'append',
          'anchor_scene_id': sceneId,
          'anchor_choice_index': 1,
        },
      };
      await pumpSheet(tester, api, tab: 1);
      await reveal(tester, 'Lanjutkan setelah bagian ini');
      final select = find.byType(DropdownButtonFormField<String>);
      expect(
        tester.widget<DropdownButtonFormField<String>>(select).initialValue,
        '${Uri.encodeComponent(sceneId)}|choice:1',
      );
      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpul bercabang → Abaikan telepon').last);
      await tester.pumpAndSettle();
      await reveal(tester, 'Tinjau dan terapkan ke draf');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tinjau dan terapkan ke draf'),
            )
            .onPressed,
        isNull,
      );
      await reveal(tester, 'Lanjutkan setelah bagian ini');
      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpul bercabang → Jawab telepon').last);
      await tester.pumpAndSettle();
      await reveal(tester, 'Tinjau dan terapkan ke draf');
      await tester.tap(find.text('Tinjau dan terapkan ke draf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terapkan draf'));
      await tester.pumpAndSettle();
      expect(api.lastBody?['anchor_scene_id'], sceneId);
      expect(api.lastBody?['anchor_choice_index'], 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Classic append does not offer a misleading Modern insertion point',
    (tester) async {
      final api = FixtureAiApi();
      api.data['series'] = {...aiMap(api.data['series']), 'au_type': 'classic'};
      api.data['canvas'] = {
        ...aiMap(api.data['canvas']),
        'is_empty': false,
        'anchors': [
          {'id': '5', 'title': 'Slide 1'},
        ],
      };
      await pumpSheet(tester, api, tab: 1);
      await reveal(tester, 'Buat draf dari rencana');
      expect(find.text('Lanjutkan setelah bagian ini'), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find
                  .ancestor(
                    of: find.text('Buat draf dari rencana'),
                    matching: find.byWidgetPredicate((w) => w is FilledButton),
                  )
                  .first,
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Buat draf dari rencana'));
      await tester.pumpAndSettle();
      expect(api.lastBody?['insert_mode'], 'append');
      expect(api.lastBody?.containsKey('anchor_scene_id'), false);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Modern branching node offers only an actual chosen branch', (
    tester,
  ) async {
    final api = FixtureAiApi();
    api.data['canvas'] = {
      ...aiMap(api.data['canvas']),
      'is_empty': false,
      'anchors': [
        {
          'id': 'pick',
          'title': 'Percabangan',
          'choices': [
            {'index': 0, 'label': 'Jawab'},
          ],
        },
      ],
    };
    await pumpSheet(tester, api, tab: 1);
    await reveal(tester, 'Lanjutkan setelah bagian ini');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    expect(find.text('Percabangan → berikutnya'), findsNothing);
    expect(find.text('Percabangan → Jawab'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'editing Blueprint after preparing a proposal blocks the old Apply',
    (tester) async {
      final api = FixtureAiApi();
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'proposal': {
          'id': 'old-proposal',
          'insert_mode': 'append',
          'summary': 'Old approved direction',
          'content': {
            'scenes': [
              {'text': 'Old idea'},
            ],
          },
        },
      };
      await pumpSheet(tester, api, tab: 1);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Judul rencana episode'),
        'A different direction',
      );
      await reveal(tester, 'Tinjau dan terapkan ke draf');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tinjau dan terapkan ke draf'),
            )
            .onPressed,
        isNull,
      );
      expect(api.calls.contains('apply'), false);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'inline proposal cannot apply from a different selected story part',
    (tester) async {
      final api = FixtureAiApi();
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'proposal': {
          'id': 'inline-one',
          'insert_mode': 'append',
          'target_id': 'scene-original',
          'summary': 'Polesan bagian asli',
          'content': {
            'scenes': [
              {'text': 'Dialog baru'},
            ],
          },
        },
      };
      await pumpSheet(tester, api, tab: 1, target: 'scene-other');
      await reveal(tester, 'Tinjau dan terapkan ke draf');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tinjau dan terapkan ke draf'),
            )
            .onPressed,
        isNull,
      );
      await reveal(
        tester,
        'Usulan ini dibuat untuk bagian lain. Buka bagian semula atau siapkan usulan baru untuk bagian yang sedang dipilih.',
      );
      expect(find.textContaining('bagian lain'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'inline apply keeps stored placement while new generation controls change',
    (tester) async {
      final api = FixtureAiApi();
      api.data['canvas'] = {...aiMap(api.data['canvas']), 'is_empty': true};
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'proposal': {
          'id': 'inline-one',
          'insert_mode': 'append',
          'target_id': 'scene-original',
          'summary': 'Polesan bagian asli',
          'content': {
            'scenes': [
              {'text': 'Dialog baru'},
            ],
          },
        },
      };
      await pumpSheet(tester, api, tab: 1, target: 'scene-original');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Judul rencana episode'),
        'Arah kanvas berikutnya',
      );
      await reveal(tester, 'Isi draf kosong');
      await tester.tap(find.text('Isi draf kosong'));
      await tester.pumpAndSettle();
      await reveal(tester, 'Tinjau dan terapkan ke draf');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tinjau dan terapkan ke draf'),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Tinjau dan terapkan ke draf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terapkan draf'));
      await tester.pumpAndSettle();
      expect(api.lastBody?['insert_mode'], 'append');
      expect(api.lastBody?.containsKey('anchor_scene_id'), false);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'running AI sheet fits a small phone when the keyboard is visible',
    (tester) async {
      final api = FixtureAiApi()..keepRunning = true;
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'active_job': {'id': 'working', 'status': 'running'},
      };
      tester.view.physicalSize = const Size(320, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => SizedBox(
                    height: MediaQuery.sizeOf(context).height * .94,
                    child: AiStoryPartnerSheet(
                      seriesId: 10,
                      episodeId: 103,
                      accountId: '7',
                      api: api,
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Tutup panel AI'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'goals preserve the unsent brief and submit one explicit plan job',
    (tester) async {
      final api = FixtureAiApi();
      await pumpSheet(tester, api);
      await reveal(tester, 'Kirim diskusi');
      final brief = find.widgetWithText(
        TextField,
        'Ide, pertanyaan, atau arah cerita',
      );
      await tester.enterText(
        brief,
        'Laras menemukan surat dari teman lamanya.',
      );
      await revealKey(tester, 'ai-goal-plan', delta: -250);
      await tester.tap(find.byKey(const ValueKey('ai-goal-plan')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(brief).controller!.text,
        'Laras menemukan surat dari teman lamanya.',
      );
      expect(api.startBodies, isEmpty);
      await revealKey(tester, 'ai-goal-submit');
      await tester.tap(find.byKey(const ValueKey('ai-goal-submit')));
      await tester.pumpAndSettle();
      expect(api.startBodies, hasLength(1));
      expect(api.lastAction, 'chat');
      expect(api.startBodies.single['intent'], 'blueprint');
      expect(
        api.startBodies.single['message'],
        'Laras menemukan surat dari teman lamanya.',
      );
      expect(api.calls.contains('apply'), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('starter examples stay local and retain the author brief', (
    tester,
  ) async {
    final api = FixtureAiApi();
    await pumpSheet(tester, api);
    final brief = find.widgetWithText(
      TextField,
      'Ide, pertanyaan, atau arah cerita',
    );
    await reveal(tester, 'Kirim diskusi');
    await tester.enterText(brief, 'Catatan author yang belum dikirim.');
    await revealKey(tester, 'ai-starter-use', delta: -250);
    await tester.tap(find.byKey(const ValueKey('ai-starter-use')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(brief).controller!.text,
      startsWith('Catatan author yang belum dikirim.'),
    );
    expect(
      tester.widget<TextField>(brief).controller!.text,
      contains('ide konflik'),
    );
    expect(api.startBodies, isEmpty);
    expect(api.calls.contains('memory'), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'draft preview keeps named speakers and expands every line locally',
    (tester) async {
      final api = FixtureAiApi();
      api.data['canvas'] = {
        ...aiMap(api.data['canvas']),
        'character_names': {'laras': 'Laras'},
        'anchors': [
          {'id': 'saved', 'title': 'Adegan tersimpan'},
        ],
      };
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'proposal': {
          'id': 'readable',
          'kind': 'modern',
          'summary': 'Adegan panggilan',
          'content': {
            'scenes': [
              {
                'id': 'call',
                'type': 'call',
                'title': 'Telepon malam',
                'transcript': [
                  for (var i = 1; i <= 12; i++)
                    {'sender': 'laras', 'text': 'Kalimat panggilan $i'},
                ],
                'media_url': 'https://example.test/call.webp',
                'next': 'choice',
              },
              {
                'id': 'choice',
                'type': 'choice',
                'title': 'Keputusan Laras',
                'choices': [
                  {'text': 'Jawab telepon', 'to': 'call'},
                  {'text': 'Lanjutkan perjalanan', 'to': 'saved'},
                ],
              },
            ],
          },
        },
      };
      await pumpSheet(tester, api, tab: 1);
      await reveal(tester, 'Laras: Kalimat panggilan 1');
      expect(find.text('Laras: Kalimat panggilan 1'), findsOneWidget);
      expect(find.text('Laras: Kalimat panggilan 12'), findsNothing);
      final requests = api.calls.length;
      await revealKey(tester, 'ai-preview-expand-0');
      await tester.tap(find.byKey(const ValueKey('ai-preview-expand-0')));
      await tester.pumpAndSettle();
      await reveal(tester, 'Laras: Kalimat panggilan 12');
      expect(find.text('Laras: Kalimat panggilan 12'), findsOneWidget);
      expect(api.calls.length, requests);
      await reveal(tester, 'Pilihan: Jawab telepon → Telepon malam');
      expect(
        find.text('Pilihan: Jawab telepon → Telepon malam'),
        findsOneWidget,
      );
      expect(
        find.text('Pilihan: Lanjutkan perjalanan → Adegan tersimpan'),
        findsOneWidget,
      );
      expect(api.calls.contains('apply'), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a full episode disables new drafts and explains the next action',
    (tester) async {
      final api = FixtureAiApi();
      api.data['canvas'] = {...aiMap(api.data['canvas']), 'max_new_units': 0};
      await pumpSheet(tester, api, tab: 1);
      await reveal(tester, 'Buat draf dari rencana');
      final prepare = tester.widget<ButtonStyleButton>(
        find
            .ancestor(
              of: find.text('Buat draf dari rencana'),
              matching: find.byWidgetPredicate(
                (widget) => widget is ButtonStyleButton,
              ),
            )
            .first,
      );
      expect(prepare.onPressed, isNull);
      expect(find.textContaining('batas adegan atau fitur paket akun'), findsOneWidget);
      expect(api.startBodies, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('English goals fit a narrow dark phone with larger text', (
    tester,
  ) async {
    ApiService.setLanguageCode('en');
    final api = FixtureAiApi();
    await pumpSheet(
      tester,
      api,
      width: 320,
      brightness: Brightness.dark,
      textScale: 1.35,
    );
    expect(find.text('Find ideas'), findsOneWidget);
    expect(find.text('Episode plan'), findsOneWidget);
    await revealKey(tester, 'ai-goal-submit');
    expect(find.text('Send discussion'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(api.startBodies, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'review next steps and plan approval do not generate or apply silently',
    (tester) async {
      final api = FixtureAiApi();
      api.data['session'] = {
        ...aiMap(api.data['session']),
        'blueprint': {
          ...aiMap(aiMap(api.data['session'])['blueprint']),
          'approved': false,
        },
      };
      await pumpSheet(tester, api);
      await reveal(tester, 'Tinjau rencana episode');
      await tester.tap(find.text('Tinjau rencana episode'));
      await tester.pumpAndSettle();
      expect(api.startBodies, isEmpty);
      await reveal(tester, 'Setujui rencana episode');
      await tester.tap(find.text('Setujui rencana episode'));
      await tester.pumpAndSettle();
      expect(api.calls.contains('blueprint'), isTrue);
      expect(api.startBodies, isEmpty);
      expect(api.calls.contains('apply'), isFalse);
      await reveal(tester, 'Buat draf dari rencana');
      await tester.tap(find.text('Buat draf dari rencana'));
      await tester.pumpAndSettle();
      expect(api.startBodies, hasLength(1));
      await tester.tap(find.text('Diskusi'));
      await tester.pumpAndSettle();
      await reveal(tester, 'Baca draf');
      await tester.tap(find.text('Baca draf'));
      await tester.pumpAndSettle();
      expect(find.text('Kembali ke rencana episode'), findsOneWidget);
      expect(find.text('Dialog hasil fixture'), findsOneWidget);
      expect(api.startBodies, hasLength(1));
      expect(api.calls.contains('apply'), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'near-limit briefs survive goal changes without prefixes or extra calls',
    (tester) async {
      final api = FixtureAiApi();
      api.data['capabilities'] = {
        ...aiMap(api.data['capabilities']),
        'max_prompt_chars': 180,
      };
      final brief = '${List.filled(179, 'a').join()}🌙';
      await pumpSheet(tester, api);
      await reveal(tester, 'Kirim diskusi');
      final field = find.widgetWithText(
        TextField,
        'Ide, pertanyaan, atau arah cerita',
      );
      await tester.enterText(field, brief);
      for (final goal in ['continue', 'ideas', 'plan']) {
        await revealKey(tester, 'ai-goal-$goal', delta: -250);
        await tester.tap(find.byKey(ValueKey('ai-goal-$goal')));
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(field).controller!.text, brief);
        expect(api.startBodies, isEmpty);
      }
      await revealKey(tester, 'ai-goal-submit');
      await tester.tap(find.byKey(const ValueKey('ai-goal-submit')));
      await tester.pumpAndSettle();
      expect(api.startBodies, hasLength(1));
      expect(api.startBodies.single['message'], brief);
      expect('${api.startBodies.single['message']}'.runes.length, 180);
      expect(api.startBodies.single['intent'], 'blueprint');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a failed accepted job retains the author brief for revision', (
    tester,
  ) async {
    final api = FixtureAiApi()..jobFailureCode = 'provider_refused';
    await pumpSheet(tester, api);
    await reveal(tester, 'Kirim diskusi');
    final field = find.widgetWithText(
      TextField,
      'Ide, pertanyaan, atau arah cerita',
    );
    await tester.enterText(field, 'Arah cerita author harus tetap tersimpan.');
    await tester.tap(find.text('Kirim diskusi'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(field).controller!.text,
      'Arah cerita author harus tetap tersimpan.',
    );
    expect(api.startBodies, hasLength(1));
    expect(api.calls.contains('apply'), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'English unavailable state uses safe copy instead of backend reason text',
    (tester) async {
      ApiService.setLanguageCode('en');
      final api = FixtureAiApi();
      api.data['capabilities'] = {
        'enabled': true,
        'configured': false,
        'can_generate': false,
        'reason': 'Indonesian or raw-provider-fixture',
      };
      await pumpSheet(tester, api);
      expect(find.textContaining('not configured'), findsOneWidget);
      expect(find.textContaining('raw-provider-fixture'), findsNothing);
      expect(api.startBodies, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'legacy replies can show three questions on a narrow phone without extra AI calls',
    (tester) async {
      final api = FixtureAiApi()
        ..resultOverride = {
          'reply_text': 'Mari pastikan detail cerita.',
          'clarifying_questions': [
            'Siapa tokoh utamanya?',
            'Di mana mereka bertemu?',
            'Apa yang belum mereka ketahui?',
          ],
        };
      await pumpSheet(tester, api, width: 320);
      await reveal(tester, 'Kirim diskusi');
      await tester.enterText(
        find.widgetWithText(TextField, 'Ide, pertanyaan, atau arah cerita'),
        'Bantu menentukan konflik.',
      );
      await tester.tap(find.text('Kirim diskusi'));
      await tester.pumpAndSettle();
      await reveal(tester, '• Apa yang belum mereka ketahui?');
      expect(tester.takeException(), isNull);
      expect(api.startBodies, hasLength(1));
      expect(api.calls.contains('memory'), isFalse);
      expect(api.calls.contains('apply'), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'unavailable copy follows the current UI locale independently of API locale',
    (tester) async {
      ApiService.setLanguageCode('en');
      final api = FixtureAiApi();
      api.data['capabilities'] = {
        'enabled': true,
        'configured': false,
        'can_generate': false,
      };
      await pumpSheet(tester, api, locale: 'id');
      expect(find.textContaining('belum dikonfigurasi'), findsOneWidget);
      expect(find.textContaining('not configured'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'source-only learning does not offer unsupported drafting goals',
    (tester) async {
      final api = FixtureAiApi();
      await pumpSheet(tester, api, sourceOnly: true);
      for (final goal in aiStoryGoals) {
        expect(find.byKey(ValueKey('ai-goal-$goal')), findsNothing);
      }
      expect(find.text('Rencana episode'), findsNothing);
      expect(find.byKey(const ValueKey('ai-goal-submit')), findsNothing);
      expect(api.startBodies, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('missing character labels never expose plan character IDs', (
    tester,
  ) async {
    final api = FixtureAiApi();
    api.data['canvas'] = {...aiMap(api.data['canvas']), 'character_names': {}};
    final blueprint = aiMap(aiMap(api.data['session'])['blueprint']);
    final beats = aiList(blueprint['beats']);
    beats[0] = {
      ...aiMap(beats[0]),
      'character_keys': ['secret_char_42'],
    };
    api.data['session'] = {
      ...aiMap(api.data['session']),
      'blueprint': {...blueprint, 'beats': beats},
    };
    await pumpSheet(tester, api, tab: 1);
    await reveal(tester, 'Buat draf dari rencana');
    expect(find.textContaining('secret_char_42'), findsNothing);
    expect(find.textContaining('Tokoh tersimpan 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'an external episode opened from its menu offers source learning only',
    (tester) async {
      final api = FixtureAiApi();
      api.data['episode'] = {
        ...aiMap(api.data['episode']),
        'modern_source_type': 'external_link',
      };
      await pumpSheet(tester, api);
      expect(find.byKey(const ValueKey('ai-goal-plan')), findsNothing);
      expect(find.byKey(const ValueKey('ai-goal-submit')), findsNothing);
      await tester.tap(find.text('Rencana episode'));
      await tester.pumpAndSettle();
      expect(find.text('Buat draf dari rencana'), findsNothing);
      expect(api.startBodies, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
