import 'package:au_reader/core/routing/classic_playground_route.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/author/studio/classic_local_draft.dart';
import 'package:au_reader/features/author/studio/classic_playground_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Playground follows approved return target through auth routes', () {
    final login = Uri.parse(classicPlaygroundReturnTo('/login'));
    expect(returnsToClassicPlayground(login), isTrue);
    expect(
      returnsToClassicPlayground(
        Uri.parse(keepClassicPlaygroundReturn('/register', login)),
      ),
      isTrue,
    );
    expect(
      keepClassicPlaygroundReturn(
        '/register',
        Uri.parse('/login?next=//example.org'),
      ),
      '/register',
    );
  });

  testWidgets('guest can persist and continue Playground through sign in', (
    tester,
  ) async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    final router = GoRouter(
      initialLocation: classicPlaygroundPath,
      routes: [
        GoRoute(
          path: classicPlaygroundPath,
          builder: (_, _) => const ClassicPlaygroundScreen(),
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Text('Login destination')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Judul Draft AU'),
      'Draf tamu',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut ke Studio'));
    await tester.pumpAndSettle();
    expect(find.text('Login destination'), findsOneWidget);
    expect(
      router.routeInformationProvider.value.uri.queryParameters['next'],
      classicPlaygroundPath,
    );
    expect((await ClassicLocalDraftStore().load())?.title, 'Draf tamu');
  });

  test(
    'resume from failed cast setup preserves a single episode and message identity',
    () async {
      final store = ClassicLocalDraftStore();
      final draft = ClassicLocalDraft(
        title: 'Hujan',
        aspectRatio: '3:4',
        characters: [
          {'char_key': 'raka', 'display_name': 'Raka'},
        ],
        panels: [
          {
            'local_id': 'p1',
            'theme': 'dark',
            'doc_json': {
              'contactId': 'raka',
              'messages': [
                {'text': 'Tunggu', 'isMe': false},
              ],
            },
          },
        ],
      );
      final paths = <String>[];
      var blocked = true;
      Future<ApiResponse> post(
        String path, {
        Map<String, dynamic>? body,
      }) async {
        paths.add(path);
        if (path == 'author/series') {
          expect(body?['au_type'], 'classic');
          return ApiResponse(
            success: true,
            message: '',
            data: {
              'data': {'id': 50},
            },
          );
        }
        if (path.endsWith('/episodes')) {
          return ApiResponse(
            success: true,
            message: '',
            data: {
              'data': {
                'episode': {'id': 77},
              },
            },
          );
        }
        expect(body?['char_key'], 'raka');
        return ApiResponse(
          success: !blocked,
          message: 'Karakter belum tersimpan.',
          statusCode: blocked ? 422 : 200,
        );
      }

      Future<ClassicPlaygroundTarget> run(String account) async =>
          prepareClassicPlaygroundSync(
            draft: await store.load() ?? draft,
            store: store,
            accountId: account,
            currentAccount: () => account,
            post: post,
          );

      await expectLater(run('a'), throwsStateError);
      await expectLater(run('b'), throwsStateError);
      expect((await store.load())!.targetsEpisode('a', 50, 77), isFalse);
      blocked = false;
      final target = await run('a');
      await run('a');
      expect(paths, [
        'author/series',
        'author/series/50/episodes',
        'author/series/50/classic-characters',
        'author/series/50/classic-characters',
      ]);
      expect(target.episodeId, 77);
      final saved = (await store.load())!;
      expect(saved.targetsEpisode('a', 50, 77), isTrue);
      expect(saved.targetsEpisode('b', 50, 77), isFalse);
      final panel = saved.studioPanels().single;
      expect(panel['client_uid'], 'p1');
      expect(panel['doc_json']['messages'][0]['senderId'], 'raka');
      expect(panel['doc_json']['aspectRatio'], '3:4');
      await store.clearIfUnchanged(saved);
      expect(await store.load(), isNull);
    },
  );
}
