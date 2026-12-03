import 'helpers/test_locale.dart';
import 'dart:async';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/gamification/screens/badges_screen.dart';
import 'package:au_reader/features/gamification/screens/gamification_dashboard_screen.dart';
import 'package:au_reader/features/gamification/screens/leaderboard_screen.dart';
import 'package:au_reader/features/reader/screens/activity_screen.dart';
import 'package:au_reader/features/reader/screens/badge_collection_screen.dart';
import 'package:au_reader/features/reader/screens/collections_screen.dart';
import 'package:au_reader/features/reader/screens/following_screen.dart';
import 'package:au_reader/features/reader/screens/home_screen.dart';
import 'package:au_reader/features/reader/screens/library_screen.dart';
import 'package:au_reader/features/reader/screens/missions_screen.dart';
import 'package:au_reader/features/reader/screens/my_comments_screen.dart';
import 'package:au_reader/features/reader/screens/reading_screen.dart';
import 'package:au_reader/features/reader/screens/search_screen.dart';
import 'package:au_reader/features/reader/screens/series_detail_screen.dart';
import 'package:au_reader/features/reader/screens/wallet_screen.dart';
import 'package:au_reader/features/shared/providers/notification_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ReaderAuth extends AuthProvider {
  @override
  bool get isLoggedIn => true;
  @override
  Map<String, dynamic> get user => {
    'id': 1,
    'name': 'Fixture Reader',
    'role': 'reader',
    'coins': 0,
    'avatar_url': null,
    'bio': null,
    'username': null,
  };
}

dynamic _canonical(String path) {
  if (path.endsWith('/wallet/badges')) return {'badges': [], 'earned': []};
  if (path.endsWith('/gamification/daily-status')) {
    return {
      'level': 1,
      'total_xp': 10,
      'xp_in_level': 10,
      'xp_needed': 100,
      'daily_progress': [],
      'total_earned_today': 0,
      'total_max_today': 0,
    };
  }
  if (path.endsWith('/leaderboard/overview')) {
    return {
      'season': null,
      'my_level': 1,
      'my_xp': {'total_xp': 10},
      'my_season_xp': {'xp': 0},
      'my_season_spending': {'total_spent': 0},
      'next_level_xp': 100,
    };
  }
  if (path.endsWith('/reader/fyp')) return <String, dynamic>{};
  if (path.contains('/reader/search') || path.endsWith('/comments/me')) {
    return {
      'data': [],
      'users': [],
      'meta': {'page': 1, 'last_page': 1, 'total': 0},
    };
  }
  if (path.endsWith('/reader/collections')) return {'data': []};
  if (path.endsWith('/reader/collections/1')) {
    return {'id': 1, 'name': 'Fixture', 'series': []};
  }
  if (path.endsWith('/notifications')) return {'data': [], 'unread_count': 0};
  if (path.endsWith('/notifications/unread-count')) return {'unread_count': 0};
  if (path.endsWith('/reader/series/1/episodes/1')) {
    return {
      'locked': true,
      'episode': {'id': 1, 'title': 'Fixture Episode', 'price_coins': 5},
      'au_type': 'classic',
      'preview_pages': [],
      'pages': [],
    };
  }
  if (path.endsWith('/reader/series/1')) {
    return {
      'id': 1,
      'title': 'Fixture Series',
      'synopsis': null,
      'cover_url': null,
      'author': {'id': 2, 'name': 'Fixture Author', 'avatar_url': null},
      'au_type': 'classic',
      'status': 'ongoing',
      'episodes': [],
    };
  }
  return <dynamic>[];
}

void main() {
  setUp(setIndonesianTestPreferences);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in <String, List<String>>{
      'PlusJakartaSans': [
        'PlusJakartaSans-Regular.ttf',
        'PlusJakartaSans-Bold.ttf',
      ],
      'Fraunces': ['Fraunces-Bold.ttf'],
      'SpaceGrotesk': ['SpaceGrotesk-Bold.ttf'],
      'BricolageGrotesque': ['BricolageGrotesque-Bold.ttf'],
    }.entries) {
      final loader = FontLoader(font.key);
      for (final asset in font.value) {
        loader.addFont(rootBundle.load('assets/fonts/$asset'));
      }
      await loader.load();
    }
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({'pref_language_code': 'id', });
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://fixture.invalid/api/v1');
  });
  tearDown(() => ApiService.setClientForTesting(null));

  Widget app(Widget screen) => MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _ReaderAuth()),
      ChangeNotifierProvider(create: (_) => NotificationProvider()),
    ],
    child: MaterialApp(
      locale: indonesianTestLocale,
      supportedLocales: testSupportedLocales,
      localizationsDelegates: testLocalizationsDelegates,
      theme: AppTheme.buildTheme(
        preset: AppThemePreset.popPanel,
        brightness: Brightness.light,
      ),
      home: Scaffold(body: screen),
    ),
  );

  Future<void> drain(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final screens = <String, Widget Function()>{
    'home': () => const ReaderHomeScreen(),
    'search': () => const SearchScreen(),
    'library_history': () => const LibraryScreen(),
    'library_bookmarks': () => const LibraryScreen(initialTab: 1),
    'library_unlocked': () => const LibraryScreen(initialTab: 2),
    'library_collections': () => const LibraryScreen(initialTab: 3),
    'series_detail': () => const SeriesDetailScreen(seriesId: 1),
    'reading_locked': () => const ReadingScreen(seriesId: 1, episodeId: 1),
    'following': () => const FollowingScreen(),
    'wallet': () => const WalletScreen(),
    'collections': () => const CollectionsScreen(),
    'collection_detail': () => const CollectionDetailScreen(
      collectionId: 1,
      collectionName: 'Fixture',
    ),
    'activity': () => const ActivityScreen(),
    'my_comments': () => const MyCommentsScreen(),
    'missions': () => const MissionsScreen(),
    'badge_collection': () => const BadgeCollectionScreen(),
    'badges': () => const BadgesScreen(),
    'gamification_dashboard': () => const GamificationDashboardScreen(),
    'leaderboard': () => const LeaderboardScreen(),
  };
  for (final scenario in ['503', 'null']) {
    for (final name in [
      'home',
      'search',
      'library_history',
      'library_bookmarks',
      'library_unlocked',
      'badge_collection',
      'activity',
      'collections',
      'badges',
      'gamification_dashboard',
      'leaderboard',
    ]) {
      testWidgets(
        '$name $scenario is unavailable rather than confirmed empty and retries',
        (tester) async {
          var available = false;
          var mutations = 0;
          ApiService.setClientForTesting(
            MockClient((request) async {
              if (request.method != 'GET') mutations++;
              return http.Response(
                jsonEncode({
                  'success': available || scenario == 'null',
                  'data': available ? _canonical(request.url.path) : null,
                }),
                available || scenario == 'null' ? 200 : 503,
              );
            }),
          );
          await tester.pumpWidget(app(screens[name]!()));
          await drain(tester);
          expect(find.text('Coba Lagi'), findsOneWidget);
          available = true;
          await tester.tap(find.text('Coba Lagi'));
          await drain(tester);
          expect(find.text('Coba Lagi'), findsNothing);
          expect(find.byType(CircularProgressIndicator), findsNothing);
          expect(tester.takeException(), isNull);
          expect(mutations, 0);
        },
      );
    }
  }
  for (final scenario in ['canonical', 'null', '503']) {
    for (final screen in screens.entries) {
      testWidgets('${screen.key} renders bounded $scenario response on phone', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var mutations = 0;
        ApiService.setClientForTesting(
          MockClient((request) async {
            if (request.method != 'GET') mutations++;
            return http.Response(
              jsonEncode({
                'success': scenario != '503',
                'message': scenario == '503' ? 'fixture outage' : 'OK',
                'data': scenario == 'null'
                    ? null
                    : _canonical(request.url.path),
              }),
              scenario == '503' ? 503 : 200,
            );
          }),
        );
        await tester.pumpWidget(app(screen.value()));
        await drain(tester);
        expect(tester.takeException(), isNull);
        expect(find.byType(ErrorWidget), findsNothing);
        expect(
          find.byType(CircularProgressIndicator),
          findsNothing,
          reason: 'Every bounded response must finish its loading state',
        );
        expect(
          mutations,
          0,
          reason: 'Opening a screen must not create payment or content changes',
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await drain(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'collections displays nested Go collection rows and cached reload',
    (tester) async {
      ApiService.setClientForTesting(
        MockClient(
          (request) async => http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'data': [
                  {
                    'id': 1,
                    'name': 'Koleksi Kontrak',
                    'description': null,
                    'series_count': 0,
                  },
                ],
              },
            }),
            200,
          ),
        ),
      );
      await tester.pumpWidget(app(const CollectionsScreen()));
      await drain(tester);
      expect(find.text('Koleksi Kontrak'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(app(const CollectionsScreen()));
      await drain(tester);
      expect(find.text('Koleksi Kontrak'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('badges failure exposes retry and recovers server badges', (
    tester,
  ) async {
    var available = false;
    ApiService.setClientForTesting(
      MockClient(
        (request) async => http.Response(
          jsonEncode({
            'success': available,
            'data': {'earned': [], 'badges': []},
          }),
          available ? 200 : 503,
        ),
      ),
    );
    await tester.pumpWidget(app(const BadgesScreen()));
    await drain(tester);
    expect(find.text('Gagal memuat badges'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    available = true;
    await tester.tap(find.text('Coba Lagi'));
    await drain(tester);
    expect(find.text('Koleksi Lencana'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaderboard failed secondary tab finishes loading and retries', (
    tester,
  ) async {
    var available = false;
    ApiService.setClientForTesting(
      MockClient(
        (request) async => http.Response(
          jsonEncode({
            'success': available,
            'data': _canonical(request.url.path),
          }),
          available ? 200 : 503,
        ),
      ),
    );
    await tester.pumpWidget(app(const LeaderboardScreen()));
    await drain(tester);
    await tester.tap(find.text('Top Supporter'));
    await drain(tester);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Coba Lagi'), findsOneWidget);
    available = true;
    await tester.tap(find.text('Coba Lagi'));
    await drain(tester);
    expect(find.text('Coba Lagi'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final lateFailure in [false, true]) {
    testWidgets('leaderboard healthy tab survives ${lateFailure ? 'late inactive response' : 'another tab error'}', (tester) async {
      final supporterResponse = Completer<http.Response>();
      ApiService.setClientForTesting(MockClient((request) async {
        if (request.url.path.endsWith('/top-supporters')) {
          return lateFailure ? supporterResponse.future : http.Response(
            jsonEncode({'success': false}), 503);
        }
        return http.Response(jsonEncode({'success': true,
          'data': request.url.path.endsWith('/top-xp')
              ? [{'user_id': 2, 'xp': 10, 'user': {'id': 2, 'name': 'Healthy XP'}}]
              : _canonical(request.url.path),
        }), 200);
      }));
      await tester.pumpWidget(app(const LeaderboardScreen()));
      await drain(tester);
      expect(find.text('Healthy XP', findRichText: true), findsOneWidget);
      await tester.tap(find.text('Top Supporter'));
      await drain(tester);
      if (!lateFailure) expect(find.text('Coba Lagi'), findsOneWidget);
      if (lateFailure) expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Top XP'));
      await drain(tester);
      expect(find.text('Healthy XP', findRichText: true), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      if (lateFailure) {
        supporterResponse.complete(http.Response(jsonEncode({'success': false}), 503));
        await drain(tester);
      }
      expect(find.text('Coba Lagi'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Healthy XP', findRichText: true), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('wallet missing catalog never invents payable package or price', (
    tester,
  ) async {
    ApiService.setClientForTesting(
      MockClient(
        (request) async => http.Response(
          jsonEncode({'success': false, 'message': 'fixture outage'}),
          503,
        ),
      ),
    );
    await tester.pumpWidget(app(const WalletScreen()));
    await drain(tester);
    expect(find.text('Starter Pack'), findsNothing);
    expect(find.text('Lanjut Bayar QRIS'), findsNothing);
    expect(find.text('Coba Lagi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('gamification null payload cannot invent reader level zero', (
    tester,
  ) async {
    ApiService.setClientForTesting(
      MockClient(
        (request) async =>
            http.Response(jsonEncode({'success': true, 'data': null}), 200),
      ),
    );
    await tester.pumpWidget(app(const GamificationDashboardScreen()));
    await drain(tester);
    expect(find.text('Level 0'), findsNothing);
    expect(find.text('Coba Lagi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'wallet catalog retry displays only server package and no automatic order',
    (tester) async {
      var available = false;
      var mutations = 0;
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.method != 'GET') mutations++;
          return http.Response(
            jsonEncode({
              'success': available,
              'data': request.url.path.endsWith('/packages')
                  ? [
                      {
                        'id': 'server_pkg',
                        'name': 'Paket Server',
                        'price_idr': 17000,
                        'coins': 120,
                        'bonus': 5,
                      },
                    ]
                  : [],
            }),
            available ? 200 : 503,
          );
        }),
      );
      await tester.pumpWidget(app(const WalletScreen()));
      await drain(tester);
      available = true;
      await tester.tap(find.text('Coba Lagi'));
      await drain(tester);
      expect(find.text('Coba Lagi'), findsNothing);
      expect(find.textContaining('125'), findsWidgets);
      expect(find.text('Starter Pack'), findsNothing);
      expect(tester.takeException(), isNull);
      expect(mutations, 0);
    },
  );

  testWidgets('wallet incomplete server package cannot invent missing price', (
    tester,
  ) async {
    var available = false;
    ApiService.setClientForTesting(
      MockClient(
        (request) async => http.Response(
          jsonEncode({
            'success': true,
            'data': request.url.path.endsWith('/packages')
                ? [
                    {
                      'id': 'broken_pkg',
                      'name': 'Incomplete Package',
                      'coins': 100,
                      if (available) 'price_idr': 17000,
                    },
                  ]
                : [],
          }),
          200,
        ),
      ),
    );
    await tester.pumpWidget(app(const WalletScreen()));
    await drain(tester);
    expect(find.text('Coba Lagi'), findsOneWidget);
    expect(find.text('Lanjut Bayar QRIS'), findsNothing);
    available = true;
    await tester.tap(find.text('Coba Lagi'));
    await drain(tester);
    expect(find.text('Coba Lagi'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wallet catalog outage preserves pending order history and resume', (tester) async {
    var mutations = 0;
    ApiService.setClientForTesting(MockClient((request) async {
      if (request.method != 'GET') mutations++;
      final catalog = request.url.path.endsWith('/packages');
      return http.Response(jsonEncode({'success': !catalog,
        'data': catalog ? null : [
          {'id': 9, 'order_id': 'FIXTURE-PENDING-9', 'status': 'pending',
            'coins': 125, 'amount_idr': 17000, 'proof_url': null},
        ],
      }), catalog ? 503 : 200);
    }));
    await tester.pumpWidget(app(const WalletScreen()));
    await drain(tester);
    expect(find.text('Riwayat Top-Up'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsOneWidget);
    expect(find.text('Lanjut Bayar QRIS'), findsNothing);
    await tester.ensureVisible(find.text('125 Koin'));
    await tester.tap(find.text('125 Koin'));
    await drain(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.textContaining('FIXTURE-PENDING-9'), findsWidgets);
    expect(mutations, 0, reason: 'Resuming existing payment must not create a new order');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'leaving comments before HTTP completion cannot update disposed screen',
    (tester) async {
      final response = Completer<http.Response>();
      ApiService.setClientForTesting(MockClient((request) => response.future));
      await tester.pumpWidget(app(const MyCommentsScreen()));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      response.complete(
        http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'data': [],
              'meta': {'last_page': 1},
            },
          }),
          200,
        ),
      );
      await drain(tester);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'library purchased rows show nested episode and actual coins spent',
    (tester) async {
      var mutations = 0;
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.method != 'GET') mutations++;
          return http.Response(
            jsonEncode({
              'success': true,
              'data': request.url.path.endsWith('/unlocked')
                  ? [
                      {
                        'id': 9,
                        'coins_spent': 25,
                        'episode_id': 1,
                        'episode': {
                          'id': 1,
                          'series_id': 1,
                          'title': 'Episode Kontrak',
                          'price_coins': 30,
                        },
                      },
                    ]
                  : _canonical(request.url.path),
            }),
            200,
          );
        }),
      );
      await tester.pumpWidget(app(const LibraryScreen(initialTab: 2)));
      await drain(tester);
      expect(find.textContaining('Episode Kontrak'), findsOneWidget);
      expect(find.textContaining('25 Koin'), findsOneWidget);
      await tester.tap(find.textContaining('Episode Kontrak'));
      await drain(tester);
      expect(find.text('Fixture Series'), findsWidgets);
      expect(tester.takeException(), isNull);
      expect(mutations, 0);
    },
  );
}
