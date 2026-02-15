// Local HTTP and editor fixtures only. No real AI provider is contacted.
import 'dart:convert';
import 'dart:io';
import 'package:au_reader/core/l10n/app_strings.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/author/ai/ai_studio_models.dart';
import 'package:au_reader/features/author/screens/modern_studio_screen.dart';
import 'package:au_reader/features/author/screens/classic_studio_screen.dart';
import 'package:au_reader/features/author/screens/page_editor_screen.dart';
import 'package:au_reader/features/author/screens/modern_external_episode_screen.dart';
import 'package:au_reader/features/author/widgets/ai_story_partner_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HostAiAuth extends AuthProvider {
  @override
  Map<String, dynamic>? get user => {'id': 7, 'role': 'author'};
  @override
  bool get isLoggedIn => true;
}

class HostModernApi extends ModernStudioApi {
  HostModernApi(this.calls);
  final List<String> calls;
  int revision = 2;
  Map<String, dynamic> document = aiMap(
    jsonDecode(
      File('../contracts/modern-studio-fixture.json').readAsStringSync(),
    ),
  );
  @override
  Future<ApiResponse> load(int id) async => ApiResponse(
    success: true,
    message: 'fixture',
    data: {'document': document, 'revision': revision, 'published_revision': 1},
  );
  @override
  Future<ApiResponse> save(
    int id,
    Map<String, dynamic> next,
    int expected,
  ) async {
    calls.add('save');
    expect(expected, revision);
    document = aiCopy(next);
    revision++;
    return load(id);
  }

  @override
  Future<ApiResponse> publish(int id, int expected) async =>
      ApiResponse(success: false, message: 'Not used by fixture');
}

void main() {
  late List<String> calls;
  late Map<String, dynamic> state;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=https://ai-host-fixture.test/api/v1',
    );
    await ApiService().setToken('fixture-author');
    calls = [];
    state = aiMap(
      jsonDecode(
        File('../contracts/ai-studio-fixture.json').readAsStringSync(),
      ),
    );
    state['capabilities'] = {
      'enabled': true,
      'configured': false,
      'can_generate': false,
      'can_apply': false,
    };
    ApiService.setClientForTesting(
      MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        dynamic payload = <String, dynamic>{};
        if (request.url.path.endsWith('/ai/state')) {
          calls.add('ai-state');
          payload = state;
        } else if (request.url.path.endsWith('/classic-studio')) {
          payload = {
            'classic_aspect_ratio': '4:5',
            'panels': [
              {
                'panel_uid': 'fixture-panel',
                'client_uid': 'fixture-client',
                'mode': 'chat',
                'skin': 'imessage_glass',
                'doc_hash': 'fixture-hash',
                'render_status': 'ready',
                'needs_rerender': false,
                'doc_json': {
                  'messages': [
                    {'senderId': 'me', 'text': 'Panel fixture tersimpan'},
                  ],
                },
              },
            ],
            'characters': [],
          };
        } else if (request.url.path.endsWith('/classic-templates')) {
          payload = {'templates': []};
        } else if (request.url.path.endsWith('/pages')) {
          payload = <dynamic>[
            {'id': 1, 'image_path': '', 'page_order': 1, 'file_size': 0},
          ];
        } else if (request.url.path.endsWith('/episodes/103')) {
          payload = {
            'id': 103,
            'series_id': 10,
            'title': 'Episode fixture',
            'modern_source_type': 'external_link',
            'coin_price': 0,
            'external_url': 'https://stories.example/fixture',
            'external_review_status': 'approved',
            'external_revision': 1,
          };
        } else if (request.url.path.endsWith('/series/10')) {
          payload = {'id': 10, 'au_type': 'classic'};
        }
        return http.Response(
          jsonEncode({'success': true, 'data': payload}),
          200,
        );
      }),
    );
  });
  tearDown(() async {
    ApiService.setClientForTesting(null);
    await ApiService().clearToken();
    dotenv.clean();
  });
  Future<void> pumpHost(WidgetTester tester, Widget host) async {
    tester.view.physicalSize = const Size(1100, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => HostAiAuth(),
        child: MaterialApp(home: host),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'clean Modern draft opens AI without invalidating its undo revision',
    (tester) async {
      final api = HostModernApi(calls);
      await pumpHost(
        tester,
        ModernStudioScreen(
          seriesId: 10,
          episodeId: 103,
          episodeTitle: 'Fixture Modern',
          api: api,
          accountId: '7',
        ),
      );
      await tester.tap(
        find.byTooltip(AppStrings.current.tr('AI Story Partner', 'Teman AI')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AiStoryPartnerSheet), findsOneWidget);
      expect(calls.where((call) => call == 'save'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'dirty Modern draft saves before loading authoritative AI context',
    (tester) async {
      final api = HostModernApi(calls);
      await pumpHost(
        tester,
        ModernStudioScreen(
          seriesId: 10,
          episodeId: 103,
          episodeTitle: 'Fixture Modern',
          api: api,
          accountId: '7',
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Judul cerita'),
        'Judul hasil edit author',
      );
      await tester.tap(
        find.byTooltip(AppStrings.current.tr('AI Story Partner', 'Teman AI')),
      );
      await tester.pumpAndSettle();
      expect(calls.indexOf('save'), lessThan(calls.indexOf('ai-state')));
      expect(calls.where((call) => call == 'save'), hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'clean Classic opens AI without rendering or rewriting saved panels',
    (tester) async {
      state['series'] = {...aiMap(state['series']), 'au_type': 'classic'};
      await pumpHost(
        tester,
        const ClassicStudioScreen(
          seriesId: 10,
          episodeId: 103,
          episodeTitle: 'Fixture Classic',
        ),
      );
      expect(
        find.textContaining('Tombol Simpan juga merender slide'),
        findsOneWidget,
      );
      await tester.tap(find.text('Teman AI'));
      await tester.pumpAndSettle();
      expect(find.byType(AiStoryPartnerSheet), findsOneWidget);
      expect(
        calls.any(
          (call) =>
              call.startsWith('PUT ') ||
              call.startsWith('POST ') ||
              call.contains('render-upload'),
        ),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'photo and external editors expose the private bridge learning entry',
    (tester) async {
      state['capabilities'] = {
        'enabled': true,
        'configured': true,
        'can_generate': true,
        'can_apply': true,
        'can_digest': true,
      };
      await pumpHost(
        tester,
        const PageEditorScreen(
          seriesId: 10,
          episodeId: 103,
          episodeTitle: 'Foto fixture',
          isClassicSeries: true,
        ),
      );
      await tester.tap(find.byTooltip('Pelajari episode foto dengan AI'));
      await tester.pumpAndSettle();
      expect(find.byType(AiStoryPartnerSheet), findsOneWidget);
      expect(find.text('Rencana episode'), findsNothing);
      expect(find.text('Kirim diskusi'), findsNothing);
      expect(find.text('Lanjutkan di Studio Classic'), findsOneWidget);
      expect(
        calls.any(
          (call) => call.startsWith('PATCH ') && call.endsWith('/103/reorder'),
        ),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
      await pumpHost(
        tester,
        const ModernExternalEpisodeScreen(seriesId: 10, episodeId: 103),
      );
      await tester.tap(find.byTooltip('Ingatan dan kelanjutan AI'));
      await tester.pumpAndSettle();
      expect(find.byType(AiStoryPartnerSheet), findsOneWidget);
      expect(find.text('Rencana episode'), findsNothing);
      expect(find.text('Kirim diskusi'), findsNothing);
      expect(calls.any((call) => call.endsWith('/uploads/media')), isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
