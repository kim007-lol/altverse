import 'helpers/test_locale.dart';
import 'dart:convert';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:au_reader/core/widgets/pop_panel.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/auth/screens/author_onboarding_screen.dart';
import 'package:au_reader/features/auth/screens/role_choice_screen.dart';
import 'package:au_reader/features/shared/providers/notification_provider.dart';
import 'package:au_reader/features/shared/screens/help_center_screen.dart';
import 'package:au_reader/features/shared/screens/notification_screen.dart';
import 'package:au_reader/features/shared/screens/reports_screen.dart';
import 'package:au_reader/features/shared/screens/settings_screen.dart';
import 'package:au_reader/features/reader/screens/reader_profile_screen.dart';
import 'package:au_reader/features/reader/screens/home_screen.dart';
import 'package:au_reader/features/author/screens/dashboard_screen.dart';
import 'package:au_reader/shared/widgets/master_screen.dart';
import 'package:au_reader/features/shared/utils/notification_navigator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AuthStub implements AuthApi {
  int userId = 1;
  String role = 'reader';
  @override
  Future<ApiResponse> get(String endpoint, {Map<String, dynamic>? queryParams}) async =>
      ApiResponse(success: true, statusCode: 200, message: 'ok', data: endpoint == ApiEndpoints.me
          ? {'id': userId, 'role': role, 'name': 'Reader $userId'}
          : {'enabled': false});
  @override
  Future<ApiResponse> post(String endpoint, {Map<String, dynamic>? body}) async =>
      ApiResponse(success: true, statusCode: 200, message: 'ok', data: {
        'access_token': 'fixture-$userId',
        'user': {'id': userId, 'role': role, 'name': 'Reader $userId'},
      });
  @override
  Future<ApiResponse> put(String endpoint, {Map<String, dynamic>? body}) => get(endpoint);
  @override
  void connectRealtime() {}
}

void main() {
  setUp(setIndonesianTestPreferences);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final font in <String, List<String>>{
      'PlusJakartaSans': ['PlusJakartaSans-Regular.ttf', 'PlusJakartaSans-Bold.ttf'],
      'BricolageGrotesque': ['BricolageGrotesque-Bold.ttf'],
      'Inter': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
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
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://shared-fixture.test/api/v1');
  });
  tearDown(() {
    ApiService.setClientForTesting(null);
    dotenv.clean();
  });

  Future<void> mount(WidgetTester tester, Widget page, {Size size = const Size(390, 844), double scale = 1, AuthProvider? auth}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MultiProvider(
      providers: [
        if (auth == null) ChangeNotifierProvider(create: (_) => AuthProvider(http: _AuthStub()))
        else ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
      ],
      child: MaterialApp(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        theme: AppTheme.buildTheme(preset: AppThemePreset.popPanel, brightness: Brightness.light), builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ), home: page),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('Reports outage has retry instead of a false empty history', (tester) async {
    var fail = true;
    ApiService.setClientForTesting(MockClient((request) async => http.Response(jsonEncode(fail
        ? {'success': false, 'message': 'fixture outage'}
        : {'success': true, 'data': {'data': []}}), fail ? 503 : 200)));
    await mount(tester, const ReportsScreen());
    expect(find.text('Gagal memuat laporan'), findsOneWidget);
    expect(find.text('Belum ada laporan terkirim'), findsNothing);
    fail = false;
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada laporan terkirim'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Notifications handles unavailable then canonical empty response', (tester) async {
    var fail = true;
    ApiService.setClientForTesting(MockClient((request) async => http.Response(jsonEncode(fail
        ? {'success': false, 'message': 'fixture outage'}
        : {'success': true, 'data': {'data': []}}), fail ? 503 : 200)));
    await mount(tester, const NotificationScreen());
    expect(find.text('Gagal memuat notifikasi'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada notifikasi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Notification preference failure keeps the dialog open and push-off stays off', (tester) async {
    SharedPreferences.setMockInitialValues({'pref_language_code': 'id', 'pref_push_notifications': false});
    var rejectSave = true;
    Map<String, dynamic>? sent;
    ApiService.setClientForTesting(MockClient((request) async {
      if (request.method == 'PUT') {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'success': !rejectSave, 'data': null}), rejectSave ? 503 : 200);
      }
      return http.Response(jsonEncode({'success': true, 'data': request.url.path.endsWith('/preferences')
          ? {'new_comment': true} : {'data': []}}), 200);
    }));
    await mount(tester, const NotificationScreen());
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan Notifikasi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Pengaturan Notifikasi'), findsOneWidget);
    expect(find.text('Pengaturan belum tersimpan. Coba lagi.'), findsOneWidget);
    expect(sent?['preferences'], isA<List>());
    expect((sent!['preferences'] as List).every((row) => row['push_enabled'] == false), isTrue);
    rejectSave = false;
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Pengaturan Notifikasi'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final setting in const {
    'Notifikasi Push': 'pref_push_notifications',
    'Peringatan Misi': 'pref_mission_alerts',
  }.entries) {
    final label = setting.key;
    testWidgets('Settings $label rolls back an unsuccessful server save', (tester) async {
      ApiService.setClientForTesting(MockClient((request) async => http.Response(jsonEncode(request.method == 'PUT'
          ? {'success': false, 'message': 'fixture outage'}
          : {'success': true, 'data': {'mission_complete': true, 'new_comment': true}}), request.method == 'PUT' ? 503 : 200)));
      await mount(tester, const SettingsScreen());
      final tile = find.ancestor(of: find.text(label), matching: find.byType(ListTile));
      await tester.ensureVisible(tile);
      await tester.tap(find.descendant(of: tile, matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.descendant(of: tile, matching: find.byType(Switch))).value, isTrue);
      expect(find.text('Pengaturan belum tersimpan. Coba lagi.'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(setting.value), isNot(false));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Shared tags keep long status labels inside a narrow card', (tester) async {
    await mount(tester, const Scaffold(body: Center(child: SizedBox(
      width: 130,
      child: PopTag(label: 'Status author sangat panjang'),
    ))), scale: 1.3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Notification action badges fit compact cards with enlarged text', (tester) async {
    await mount(tester, const Scaffold(body: Center(child: SizedBox(
      width: 150,
      child: NotificationActionBadge(label: 'Buka detail episode terbaru', color: Colors.blue),
    ))), scale: 1.3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Same-role account replacement cannot reuse the previous profile tab', (tester) async {
    ApiService.setClientForTesting(MockClient((request) async {
      final id = int.tryParse(request.url.path.split('/').last) ?? 1;
      return http.Response(jsonEncode({'success': true, 'data': request.url.path.contains('/reader/profile/')
          ? {'id': id, 'name': 'Reader $id', 'xp': 10, 'level': 1, 'xp_in_level': 10, 'xp_needed': 100, 'badges': [], 'following_authors': []}
          : {}}), 200);
    }));
    final api = _AuthStub();
    final auth = AuthProvider(http: api);
    await auth.login(email: 'a@example.test', password: 'fixture-only');
    addTearDown(auth.dispose);
    await mount(tester, const MasterScreen(role: 'reader'), auth: auth);
    await tester.tap(find.byIcon(Icons.person_outline_rounded).last);
    await tester.pumpAndSettle();
    expect(tester.widget<ReaderProfileScreen>(find.byType(ReaderProfileScreen)).userId, 1);
    api.userId = 2;
    await auth.login(email: 'b@example.test', password: 'fixture-only');
    await tester.pumpAndSettle();
    final inactiveProfile = find.byIcon(Icons.person_outline_rounded);
    await tester.tap(inactiveProfile.evaluate().isNotEmpty ? inactiveProfile.last : find.byIcon(Icons.person_rounded).last);
    await tester.pumpAndSettle();
    expect(tester.widget<ReaderProfileScreen>(find.byType(ReaderProfileScreen)).userId, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reader account replacement disposes the always mounted home and fetches the new feed', (tester) async {
    final feedSessions = <String>[];
    ApiService.setClientForTesting(MockClient((request) async {
      Object data = <String, dynamic>{};
      if (request.url.path.endsWith('/reader/fyp')) {
        final bearer = request.headers['Authorization']!;
        feedSessions.add(bearer);
        final id = bearer.endsWith('2') ? 2 : 1;
        data = {'featured': [{'id': id, 'title': 'Reader story $id'}]};
      }
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    }));
    final api = _AuthStub();
    final auth = AuthProvider(http: api);
    addTearDown(auth.dispose);
    await auth.login(email: 'a@example.test', password: 'fixture-only');
    await mount(tester, const MasterScreen(role: 'reader'), auth: auth);
    final previousState = tester.state(find.byType(ReaderHomeScreen));
    expect(find.text('Reader story 1'), findsOneWidget);
    api.userId = 2;
    await auth.login(email: 'b@example.test', password: 'fixture-only');
    await tester.pumpAndSettle();
    expect(previousState.mounted, isFalse);
    expect(feedSessions, ['Bearer fixture-1', 'Bearer fixture-2']);
    expect(find.text('Reader story 1'), findsNothing);
    expect(find.text('Reader story 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Author account replacement disposes the always mounted dashboard and fetches private data again', (tester) async {
    final dashboardSessions = <String>[];
    final seriesSessions = <String>[];
    ApiService.setClientForTesting(MockClient((request) async {
      final bearer = request.headers['Authorization']!;
      final id = bearer.endsWith('2') ? 2 : 1;
      Object data = <String, dynamic>{};
      if (request.url.path.endsWith('/author/dashboard')) {
        dashboardSessions.add(bearer);
        data = {'stats': {'total_views': id * 100, 'followers': id}, 'author_pro': {'is_active': false}};
      } else if (request.url.path.endsWith('/author/series')) {
        seriesSessions.add(bearer);
        data = [{'id': id, 'title': 'Private draft $id', 'status': 'draft', 'episodes_count': id}];
      }
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    }));
    final api = _AuthStub()..role = 'author';
    final auth = AuthProvider(http: api);
    addTearDown(auth.dispose);
    await auth.login(email: 'a@example.test', password: 'fixture-only');
    await mount(tester, const MasterScreen(role: 'author'), auth: auth);
    final previousState = tester.state(find.byType(AuthorDashboardScreen));
    expect(find.text('Private draft 1'), findsWidgets);
    api.userId = 2;
    await auth.login(email: 'b@example.test', password: 'fixture-only');
    await tester.pumpAndSettle();
    expect(previousState.mounted, isFalse);
    expect(dashboardSessions, ['Bearer fixture-1', 'Bearer fixture-2']);
    expect(seriesSessions, ['Bearer fixture-1', 'Bearer fixture-2']);
    expect(find.text('Private draft 1'), findsNothing);
    expect(find.text('Private draft 2'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  for (final page in <String, Widget>{
    'role choice': const RoleChoiceScreen(),
    'author onboarding': const AuthorOnboardingScreen(),
    'help center': const HelpCenterScreen(),
  }.entries) {
    testWidgets('${page.key} renders on a short phone with enlarged text', (tester) async {
      ApiService.setClientForTesting(MockClient((_) async => http.Response('{"success":true,"data":{}}', 200)));
      await mount(tester, page.value, size: const Size(320, 568), scale: 1.3);
      expect(tester.takeException(), isNull);
      expect(find.byType(Scaffold), findsOneWidget);
    });
  }
}
