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
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:au_reader/core/services/auth_provider.dart';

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
  String lastAction = '';
  Completer<ApiResponse>? applyGate;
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
    return ok({
      'job': {'id': 'fixture-job', 'status': 'queued'},
    });
  }

  @override
  Future<ApiResponse> job(int id, String job) async {
    calls.add('poll');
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
  setUp(() => SharedPreferences.setMockInitialValues({}));
  Future<void> pumpSheet(
    WidgetTester tester,
    FixtureAiApi api, {
    int tab = 0,
    bool Function()? current,
    Future<bool> Function(AiStudioState)? adopt,
    double width = 700,
    String? target,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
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
      await reveal(tester, 'Siapkan proposal kanvas');
      await tester.tap(find.text('Siapkan proposal kanvas'));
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
    expect(api.calls.contains('apply'), false);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('all three tabs fit a narrow phone and preserve author review', (
    tester,
  ) async {
    final api = FixtureAiApi();
    await pumpSheet(tester, api, width: 320);
    expect(tester.takeException(), isNull);
    for (final tab in ['Blueprint', 'Ingatan', 'Diskusi']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      await reveal(
        tester,
        tab == 'Blueprint'
            ? 'Siapkan proposal kanvas'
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
      await reveal(tester, 'Titik sambung Modern');
      final select = find.byType(DropdownButtonFormField<String>);
      expect(
        tester.widget<DropdownButtonFormField<String>>(select).initialValue,
        '${Uri.encodeComponent(sceneId)}|choice:1',
      );
      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpul bercabang → berikutnya').last);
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
      await reveal(tester, 'Titik sambung Modern');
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
}
