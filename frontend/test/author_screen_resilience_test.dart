import 'helpers/test_locale.dart';
import 'dart:async';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/author/screens/analytics_screen.dart';
import 'package:au_reader/features/author/screens/author_guide_screen.dart';
import 'package:au_reader/features/author/screens/au_builder_placeholder_screen.dart';
import 'package:au_reader/features/author/screens/author_notification_screen.dart';
import 'package:au_reader/features/author/screens/author_pro_screen.dart';
import 'package:au_reader/features/author/screens/create_series_screen.dart';
import 'package:au_reader/features/author/screens/dashboard_screen.dart';
import 'package:au_reader/features/author/screens/episode_management_screen.dart';
import 'package:au_reader/features/author/screens/page_editor_screen.dart';
import 'package:au_reader/features/author/screens/series_management_screen.dart';
import 'package:au_reader/features/author/screens/withdrawal_screen.dart';
import 'package:au_reader/features/shared/providers/notification_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth implements AuthApi {
  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async => ApiResponse(
    success: true,
    message: 'ok',
    data: {'id': 27, 'role': 'author', 'coins': 0},
  );
  @override
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body}) =>
      get(endpoint);
  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) =>
      get(endpoint);
  @override
  void connectRealtime() {}
}

final screens = <String, Widget Function()>{
  'guide': () => const AuthorGuideScreen(),
  'dashboard': () => const AuthorDashboardScreen(),
  'series': () => const SeriesManagementScreen(),
  'analytics': () => const AnalyticsScreen(),
  'notifications': () => const AuthorNotificationScreen(),
  'withdrawals': () => const WithdrawalScreen(),
  'pro': () => const AuthorProScreen(),
  'new series': () => const CreateSeriesScreen(),
  'episodes': () =>
      const EpisodeManagementScreen(seriesId: 57, seriesTitle: 'Kisah Uji'),
  'page editor': () => const PageEditorScreen(
    episodeId: 45,
    episodeTitle: 'Episode Uji',
    seriesId: 57,
  ),
  'studio hub': () => const AuBuilderPlaceholderScreen(),
};

String retryLabel(String screen) => const {
  'series': 'Coba Lagi',
  'analytics': 'Coba Lagi',
  'notifications': 'Coba Lagi',
  'studio hub': 'Coba Lagi',
  'withdrawals': 'Coba Lagi',
  'page editor': 'Coba lagi',
  'pro': 'Coba Lagi',
}[screen]!;

Object fixture(String path) {
  if (path.endsWith('/author/dashboard')) {
    return {
      'stats': {'total_views': 12, 'followers': 0},
      'author_pro': {'is_active': false},
    };
  }
  if (path.endsWith('/author/series/57')) {
    return {
      'id': 57,
      'title': 'Kisah Uji',
      'au_type': 'modern',
      'status': 'draft',
    };
  }
  if (path.endsWith('/author/series')) return <Object>[];
  if (path.endsWith('/notifications')) {
    return {'data': <Object>[], 'unread_count': 0};
  }
  if (path.endsWith('/notifications/unread-count')) return {'unread_count': 0};
  if (path.endsWith('/overview')) {
    return {'total_views': 10, 'followers': 1, 'author_tier': 'bronze'};
  }
  if (path.endsWith('/trend')) {
    return {
      'views': [0, 1, 2, 3],
    };
  }
  if (path.contains('top-') ||
      path.endsWith('/withdrawals') ||
      path.endsWith('/pages') ||
      path.endsWith('/episodes') ||
      path.endsWith('/genres')) {
    return <Object>[];
  }
  if (path.endsWith('/author/pro/status')) {
    return {
      'is_author_pro': false,
      'days_left': 0,
      'packages': [
        {
          'id': 'pro_3m',
          'name': 'Paket Musiman',
          'duration_days': 90,
          'price_idr': 75000,
          'monthly_equivalent_idr': 25000,
          'badge': 'HEMAT',
          'is_lifetime': false,
        },
      ],
    };
  }
  if (path.endsWith('/wallet')) return {'coins': 0};
  return <String, Object>{};
}

Object populatedFixture(String path) {
  final series = [
    {
      'id': 57,
      'title': 'Kisah Pagi yang Panjang untuk Semua Pembaca',
      'au_type': 'modern',
      'status': 'draft',
      'episodes_count': 2,
      'total_views': 1200.0,
    },
    {
      'id': 58,
      'title': 'Kisah Kedua',
      'au_type': 'classic',
      'status': 'published',
      'episodes_count': 4,
      'total_views': 600.0,
    },
  ];
  if (path.endsWith('/author/series')) return series;
  if (path.endsWith('/top-series')) return series;
  if (path.endsWith('/trend')) {
    return {
      'views': [0, null, 2.0, 3],
    };
  }
  if (path.endsWith('/top-episodes')) {
    return [
      {
        'episode_title': 'Bab Pertama yang Sangat Panjang',
        'series_title': 'Kisah Pagi',
        'episode_number': 1,
        'total_views': 500,
      },
    ];
  }
  if (path.endsWith('/notifications')) {
    return {
      'data': [
        {
          'id': 90,
          'type': 'new_follower',
          'title': 'Pengikut baru untuk karyamu',
          'message': 'Ada pembaca baru yang mengikuti ceritamu.',
          'created_at': '2026-11-20T01:00:00Z',
          'is_read': false,
        },
      ],
      'unread_count': 1,
    };
  }
  if (path.endsWith('/withdrawals')) {
    return [
      {
        'id': 12,
        'status': 'pending',
        'coins': 1000,
        'amount_idr': 64000,
        'bank_name': 'BCA',
        'account_number': '1234567890',
      },
    ];
  }
  return fixture(path);
}

Future<void> mount(
  WidgetTester tester,
  Widget child, {
  double width = 390,
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 844));
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider(http: _Auth())),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ],
      child: MaterialApp(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: child,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

void main() {
  setUp(setIndonesianTestPreferences);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({'pref_language_code': 'id', });
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://api.invalid/api/v1');
  });
  tearDown(() => ApiService.setClientForTesting(null));

  for (final entry in screens.entries) {
    for (final outage in [false, true]) {
      testWidgets(
        '${entry.key} ${outage ? '503' : 'canonical'} initial API screen stays usable',
        (tester) async {
          addTearDown(() => tester.binding.setSurfaceSize(null));
          ApiService.setClientForTesting(
            MockClient(
              (request) async => http.Response(
                jsonEncode(
                  outage
                      ? {'success': false, 'message': 'fixture outage'}
                      : {'success': true, 'data': fixture(request.url.path)},
                ),
                outage ? 503 : 200,
              ),
            ),
          );
          await mount(tester, entry.value());
          expect(tester.takeException(), isNull);
          expect(find.byType(CircularProgressIndicator), findsNothing);
          if (outage &&
              [
                'series',
                'studio hub',
                'analytics',
                'notifications',
                'withdrawals',
                'page editor',
              ].contains(entry.key)) {
            expect(
              find.text(retryLabel(entry.key)),
              findsWidgets,
              reason:
                  'failure must not be displayed as an empty author account',
            );
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final entry in screens.entries.where(
    (e) => [
      'dashboard',
      'series',
      'analytics',
      'new series',
      'pro',
      'studio hub',
      'guide',
    ].contains(e.key),
  )) {
    testWidgets(
      '${entry.key} compact phone and increased text do not overflow',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        ApiService.setClientForTesting(
          MockClient(
            (request) async => http.Response(
              jsonEncode({'success': true, 'data': fixture(request.url.path)}),
              200,
            ),
          ),
        );
        await mount(tester, entry.value(), width: 320, textScale: 1.3);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      },
    );
  }

  for (final entry in screens.entries.where(
    (e) => ['withdrawals', 'page editor'].contains(e.key),
  )) {
    testWidgets('${entry.key} disposed during request does not set state', (
      tester,
    ) async {
      final response = Completer<http.Response>();
      ApiService.setClientForTesting(MockClient((request) => response.future));
      await mount(tester, entry.value());
      await tester.pumpWidget(const SizedBox.shrink());
      response.complete(
        http.Response(jsonEncode({'success': true, 'data': <Object>[]}), 200),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final missingCatalog in [false, true]) {
    testWidgets(
      'Author Pro ${missingCatalog ? 'missing catalogue' : '503'} cannot offer invented prices',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));
        ApiService.setClientForTesting(
          MockClient(
            (request) async => http.Response(
              jsonEncode(
                missingCatalog
                    ? {
                        'success': true,
                        'data': {'is_author_pro': false, 'packages': null},
                      }
                    : {'success': false, 'message': 'fixture outage'},
              ),
              missingCatalog ? 200 : 503,
            ),
          ),
        );
        await mount(tester, const AuthorProScreen());
        expect(find.text('Lanjut Bayar'), findsNothing);
        expect(find.text(retryLabel('pro')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final entry in screens.entries.where(
    (e) => [
      'dashboard',
      'series',
      'analytics',
      'studio hub',
      'notifications',
      'withdrawals',
    ].contains(e.key),
  )) {
    testWidgets('${entry.key} populated compact account remains readable', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      ApiService.setClientForTesting(
        MockClient(
          (request) async => http.Response(
            jsonEncode({
              'success': true,
              'data': populatedFixture(request.url.path),
            }),
            200,
          ),
        ),
      );
      await mount(tester, entry.value(), width: 320, textScale: 1.3);
      expect(tester.takeException(), isNull);
      if (find.byType(Scrollable).evaluate().isNotEmpty) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -650));
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final entry in screens.entries.where(
    (e) => [
      'series',
      'analytics',
      'studio hub',
      'notifications',
      'withdrawals',
      'page editor',
      'pro',
    ].contains(e.key),
  )) {
    testWidgets('${entry.key} retry recovers after a temporary outage', (
      tester,
    ) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var outage = true;
      var calls = 0;
      ApiService.setClientForTesting(
        MockClient((request) async {
          calls++;
          return http.Response(
            jsonEncode(
              outage
                  ? {'success': false, 'message': 'fixture outage'}
                  : {'success': true, 'data': fixture(request.url.path)},
            ),
            outage ? 503 : 200,
          );
        }),
      );
      await mount(tester, entry.value());
      final previousCalls = calls;
      expect(find.text(retryLabel(entry.key)), findsWidgets);
      outage = false;
      await tester.tap(find.text(retryLabel(entry.key)).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      expect(calls, greaterThan(previousCalls));
      expect(find.text(retryLabel(entry.key)), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
