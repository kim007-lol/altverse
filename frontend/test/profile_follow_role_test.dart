import 'helpers/test_locale.dart';
import 'dart:convert';
import 'dart:io';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/reader/screens/author_profile_screen.dart';
import 'package:au_reader/features/reader/screens/following_screen.dart';
import 'package:au_reader/features/reader/screens/reader_profile_screen.dart';
import 'package:au_reader/features/reader/screens/series_detail_screen.dart';
import 'package:au_reader/features/reader/screens/design_theme_screen.dart';
import 'package:au_reader/features/reader/screens/theme_color_screen.dart';
import 'package:au_reader/features/shared/screens/settings_screen.dart';
import 'package:au_reader/features/shared/providers/notification_provider.dart';
import 'package:au_reader/shared/widgets/master_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAuthApi implements AuthApi {
  final Map<String, dynamic> user;
  _StubAuthApi(this.user);

  @override
  Future<ApiResponse> get(
    String endpoint, {
    Map<String, dynamic>? queryParams,
  }) async => ApiResponse(
    success: true,
    statusCode: 200,
    message: 'OK',
    data: {'user': user},
  );

  @override
  Future<ApiResponse> post(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async => ApiResponse(
    success: true,
    statusCode: 200,
    message: 'OK',
    data: {'access_token': 'stub-token', 'user': user},
  );

  @override
  Future<ApiResponse> put(
    String endpoint, {
    Map<String, dynamic>? body,
  }) async => ApiResponse(
    success: true,
    statusCode: 200,
    message: 'OK',
    data: {'user': user},
  );

  @override
  void connectRealtime() {}
}

Map<String, dynamic> _flatReaderProfile() => {
  'id': 21,
  'name': 'Pembaca Kontrak Flat',
  'username': null,
  'avatar_url': null,
  'banner_url': null,
  'bio': null,
  'social_links': null,
  'level': 1,
  'xp': 10,
  'exp_points': 10,
  'lifetime_xp': 10,
  'xp_in_level': 10,
  'xp_needed': 100,
  'following_count': 0,
  'bookmarks_count': 0,
  'unlocked_count': 0,
  'badges': <dynamic>[],
  'following_authors': <dynamic>[],
  'is_self': true,
  'joined_at': '2026-11-20T09:48:58Z',
};

void main() {
  setUp(() {
    HttpOverrides.global = null;
    setIndonesianTestPreferences();
  });
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final font in <String, List<String>>{
      'PlusJakartaSans': [
        'PlusJakartaSans-Regular.ttf',
        'PlusJakartaSans-Bold.ttf',
      ],
      'Inter': ['Inter-Regular.ttf', 'Inter-Bold.ttf'],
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

  late HttpServer server;
  late Future<void> Function(HttpRequest req, String body) handler;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({'pref_language_code': 'id', });
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=http://127.0.0.1:${server.port}/api/v1',
    );
    await ApiService().clearToken();
    await ApiService().setToken('stub-token');
    server.listen((req) async {
      final body = await utf8.decoder.bind(req).join();
      await handler(req, body);
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await ApiService().clearToken();
    dotenv.clean();
  });

  Future<void> writeJson(
    HttpRequest req,
    dynamic payload, {
    int status = 200,
  }) async {
    req.response.persistentConnection = false;
    req.response.statusCode = status;
    req.response.headers.contentType = ContentType.json;
    req.response.write(jsonEncode({'success': true, 'data': payload}));
    await req.response.close();
  }

  Future<void> waitFor(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 120 && !ready(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(ready(), isTrue);
  }

  Future<AuthProvider> buildSignedInProvider(Map<String, dynamic> user) async {
    final auth = AuthProvider(http: _StubAuthApi(user));
    await auth.login(email: 'test@example.com', password: 'password');
    return auth;
  }

  Widget wrapApp(
    WidgetTester tester,
    AuthProvider auth,
    Widget child, {
    AppThemePreset preset = AppThemePreset.popPanel,
    Brightness brightness = Brightness.light,
    Size size = const Size(1000, 1800),
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: MaterialApp(
        locale: indonesianTestLocale,
        supportedLocales: testSupportedLocales,
        localizationsDelegates: testLocalizationsDelegates,
        theme: AppTheme.buildTheme(preset: preset, brightness: brightness),
        home: child,
      ),
    );
  }

  testWidgets('Reader can view following list and unfollow an author', (
    tester,
  ) async {
    var toggledFollow = false;
    handler = (req, _) async {
      final path = req.uri.path;
      if (path.endsWith('/reader/following')) {
        await writeJson(req, [
          {
            'id': 2,
            'followed_id': 2,
            'pen_name': 'Aria Author',
            'name': 'Aria Author',
            'followers_count': 12,
            'series_count': 3,
          },
        ]);
        return;
      }
      if (path.endsWith('/reader/follow/2/toggle') && req.method == 'POST') {
        toggledFollow = true;
        await writeJson(req, {'following': false});
        return;
      }
      await writeJson(req, {});
    };

    final auth = await buildSignedInProvider({
      'id': 1,
      'role': 'reader',
      'name': 'Pembaca Satu',
    });

    await tester.pumpWidget(wrapApp(tester, auth, const FollowingScreen()));
    await waitFor(tester, () => find.text('Aria Author').evaluate().isNotEmpty);

    expect(find.text('Kreator Diikuti'), findsOneWidget);
    expect(find.text('Berhenti Mengikuti'), findsOneWidget);

    await tester.tap(find.text('Berhenti Mengikuti'));
    await waitFor(tester, () => toggledFollow);
    await waitFor(
      tester,
      () => find.text('Belum ada kreator diikuti').evaluate().isNotEmpty,
    );
    expect(find.text('Aria Author'), findsNothing);
  });

  testWidgets('Author sees followers only and can remove a follower', (
    tester,
  ) async {
    var removedFollower = false;
    handler = (req, _) async {
      final path = req.uri.path;
      if (path.endsWith('/author/followers')) {
        await writeJson(req, [
          {
            'id': 10,
            'follower_id': 10,
            'name': 'Rina Pembaca',
            'username': 'rinareader',
            'level': 4,
          },
        ]);
        return;
      }
      if (path.endsWith('/author/followers/10') && req.method == 'DELETE') {
        removedFollower = true;
        await writeJson(req, {'removed': true, 'follower_id': 10});
        return;
      }
      await writeJson(req, {});
    };

    final auth = await buildSignedInProvider({
      'id': 2,
      'role': 'author',
      'name': 'Aria Author',
      'has_author_profile': true,
    });

    await tester.pumpWidget(wrapApp(tester, auth, const FollowingScreen()));
    await waitFor(
      tester,
      () => find.text('Rina Pembaca').evaluate().isNotEmpty,
    );

    expect(find.text('Followers Author'), findsOneWidget);
    expect(find.text('Lv.4'), findsOneWidget);
    expect(find.text('Hapus'), findsOneWidget);

    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();

    expect(find.text('Hapus Pengikut?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await waitFor(tester, () => removedFollower);
    await waitFor(
      tester,
      () => find.text('Belum ada pengikut').evaluate().isNotEmpty,
    );
    expect(find.text('Rina Pembaca'), findsNothing);
  });

  testWidgets('AuthorProfileScreen hides Follow button in author mode', (
    tester,
  ) async {
    handler = (req, _) async {
      if (req.uri.path.endsWith('/reader/author/2/profile')) {
        await writeJson(req, {
          'author': {
            'id': 2,
            'pen_name': 'Kreator Dua',
            'username': 'kreatordua',
            'author_bio': 'Menulis AU romansa & thriller.',
            'author_tier': 'silver',
            'followers_count': 25,
            'series_count': 4,
            'total_views': 1200,
            'can_tip': true,
          },
          'series': <dynamic>[],
          'top_supporters': <dynamic>[],
          'is_following': false,
          'is_self': false,
        });
        return;
      }
      await writeJson(req, {});
    };

    final authorAuth = await buildSignedInProvider({
      'id': 9,
      'role': 'author',
      'name': 'Author Lain',
      'has_author_profile': true,
    });
    await tester.pumpWidget(
      wrapApp(tester, authorAuth, const AuthorProfileScreen(authorId: 2)),
    );
    await waitFor(tester, () => find.text('Kreator Dua').evaluate().isNotEmpty);

    expect(find.text('Ikuti'), findsNothing);
    expect(find.text('Mode Author tidak bisa Follow'), findsOneWidget);
    expect(find.text('Tip'), findsOneWidget);
  });

  testWidgets('AuthorProfileScreen shows Follow button in reader mode', (
    tester,
  ) async {
    handler = (req, _) async {
      if (req.uri.path.endsWith('/reader/author/4/profile')) {
        await writeJson(req, {
          'author': {
            'id': 4,
            'pen_name': 'Kreator Empat',
            'username': 'kreatorempat',
            'author_tier': 'silver',
            'followers_count': 25,
            'series_count': 4,
            'total_views': 1200,
            'can_tip': true,
          },
          'series': <dynamic>[],
          'top_supporters': <dynamic>[],
          'is_following': false,
          'is_self': false,
        });
        return;
      }
      await writeJson(req, {});
    };

    final readerAuth = await buildSignedInProvider({
      'id': 1,
      'role': 'reader',
      'name': 'Reader Satu',
    });
    await tester.pumpWidget(
      wrapApp(tester, readerAuth, const AuthorProfileScreen(authorId: 4)),
    );
    await waitFor(
      tester,
      () => find.text('Kreator Empat').evaluate().isNotEmpty,
    );

    expect(find.text('Ikuti'), findsOneWidget);
    expect(find.text('Mode Author tidak bisa Follow'), findsNothing);
  });

  testWidgets('Self AuthorProfileScreen surfaces follower management button', (
    tester,
  ) async {
    handler = (req, _) async {
      if (req.uri.path.endsWith('/reader/author/3/profile')) {
        await writeJson(req, {
          'author': {
            'id': 3,
            'pen_name': 'Pen Name Saya',
            'username': 'sayacreator',
            'author_tier': 'bronze',
            'followers_count': 5,
            'series_count': 1,
            'total_views': 80,
          },
          'series': <dynamic>[],
          'top_supporters': <dynamic>[],
          'is_following': false,
          'is_self': true,
        });
        return;
      }
      await writeJson(req, {});
    };

    final auth = await buildSignedInProvider({
      'id': 3,
      'role': 'author',
      'name': 'Pen Name Saya',
      'has_author_profile': true,
    });
    await tester.pumpWidget(
      wrapApp(tester, auth, const AuthorProfileScreen(authorId: 3)),
    );
    await waitFor(
      tester,
      () => find.text('Pen Name Saya').evaluate().isNotEmpty,
    );

    expect(find.text('Ubah Profil'), findsOneWidget);
    expect(find.text('Lihat & Kelola Followers (5)'), findsOneWidget);
    for (final label in ['Pusat Bantuan', 'Laporan Saya']) {
      final shortcut = find.text(label);
      expect(shortcut, findsOneWidget);
      final tile = tester.widget<ListTile>(find.ancestor(of: shortcut, matching: find.byType(ListTile)));
      tile.onTap!();
      await tester.pump();
      if (label == 'Laporan Saya') {
        await waitFor(tester, () => find.text('Belum ada laporan terkirim').evaluate().isNotEmpty);
      } else {
        await tester.pumpAndSettle();
        expect(find.text('Pusat Bantuan'), findsOneWidget);
      }
      Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'ReaderProfileScreen renders flat numeric XP and nullable profile fields',
    (tester) async {
      handler = (req, _) async {
        await writeJson(req, _flatReaderProfile());
      };
      final auth = await buildSignedInProvider({
        'id': 21,
        'role': 'reader',
        'name': 'Pembaca Kontrak Flat',
        'coins': 0,
      });

      await tester.pumpWidget(
        wrapApp(tester, auth, const ReaderProfileScreen(userId: 21)),
      );
      await waitFor(
        tester,
        () => find.text('Pembaca Kontrak Flat').evaluate().isNotEmpty,
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
      expect(find.text('Profil Saya'), findsOneWidget);
      expect(find.text('Ubah Profil'), findsOneWidget);
      expect(find.textContaining('10 / 100 XP'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator).first,
            )
            .value,
        closeTo(0.1, 0.0001),
      );
    },
  );

  for (final preset in AppThemePreset.values) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'Profile and related pages render on phone ${preset.name} ${brightness.name}',
        (tester) async {
          handler = (req, _) async {
            await writeJson(
              req,
              req.uri.path.endsWith('/reader/profile/21')
                  ? _flatReaderProfile()
                  : <String, dynamic>{},
            );
          };
          final auth = await buildSignedInProvider({
            ..._flatReaderProfile(),
            'role': 'reader',
            'coins': 0,
          });
          Widget app(Widget screen) => wrapApp(
            tester,
            auth,
            screen,
            preset: preset,
            brightness: brightness,
            size: const Size(390, 844),
          );

          await tester.pumpWidget(app(const ReaderProfileScreen(userId: 21)));
          await waitFor(
            tester,
            () => find.text('Pembaca Kontrak Flat').evaluate().isNotEmpty,
          );
          expect(tester.takeException(), isNull);
          expect(find.byType(ErrorWidget), findsNothing);

          for (final page in <(Widget, String)>[
            (const SettingsScreen(), 'Pengaturan'),
            (const DesignThemeScreen(), 'Tema Desain'),
            (const ThemeColorScreen(), 'Tema Aplikasi'),
          ]) {
            await tester.pumpWidget(app(page.$1));
            if (page.$1 is SettingsScreen) {
              await waitFor(tester, () =>
                  find.text('Preferensi notifikasi belum dapat dimuat.').evaluate().isNotEmpty);
            }
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 40)),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: page.$2);
            expect(find.byType(ErrorWidget), findsNothing, reason: page.$2);
            expect(find.text(page.$2), findsWidgets);
          }
        },
      );
    }
  }

  for (final legacy in [false, true]) {
    testWidgets(
      'Full-page public profile supports ${legacy ? 'legacy XP object' : 'flat numeric XP'}',
      (tester) async {
        handler = (req, _) async {
          await writeJson(req, {
            ..._flatReaderProfile(),
            'is_self': false,
            if (legacy)
              'xp': {'level': 3, 'current_xp': 70, 'next_level_xp': 200},
          });
        };
        final auth = await buildSignedInProvider({
          'id': 1,
          'role': 'reader',
          'name': 'Viewer Reader',
        });
        await tester.pumpWidget(
          wrapApp(
            tester,
            auth,
            const ReaderProfileScreen(userId: 21),
            size: const Size(390, 844),
          ),
        );
        await waitFor(
          tester,
          () => find.text('Pembaca Kontrak Flat').evaluate().isNotEmpty,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(ErrorWidget), findsNothing);
        expect(find.text('Ubah Profil'), findsNothing);
        expect(
          find.textContaining(legacy ? '70 / 200 XP' : '10 / 100 XP'),
          findsOneWidget,
        );
        expect(find.text(legacy ? 'Level 3' : 'Level 1'), findsOneWidget);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator).first,
              )
              .value,
          closeTo(legacy ? 0.35 : 0.1, 0.0001),
        );
      },
    );
  }

  testWidgets(
    'Profile tab and cached return keep content visible in reader shell',
    (tester) async {
      handler = (req, _) async {
        await writeJson(
          req,
          req.uri.path.endsWith('/reader/profile/21')
              ? _flatReaderProfile()
              : <String, dynamic>{},
        );
      };
      final auth = await buildSignedInProvider({
        ..._flatReaderProfile(),
        'role': 'reader',
        'coins': 0,
      });
      await tester.pumpWidget(
        wrapApp(
          tester,
          auth,
          ChangeNotifierProvider(
            create: (_) => NotificationProvider(),
            child: const MasterScreen(role: 'reader'),
          ),
          size: const Size(390, 844),
        ),
      );
      await tester.tap(find.byIcon(Icons.person_outline_rounded));
      await waitFor(
        tester,
        () => find.text('Profil Saya').evaluate().isNotEmpty,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
      expect(find.text('Profil'), findsOneWidget);
      expect(
        tester.widget<IndexedStack>(find.byType(IndexedStack).first).index,
        4,
      );

      await tester.tap(find.byIcon(Icons.home_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.person_outline_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Profil Saya'), findsOneWidget);
      expect(find.textContaining('10 / 100 XP'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.byType(ErrorWidget), findsNothing);
    },
  );

  for (final role in ['reader', 'author']) {
    for (final socialJson in ['[]', 'null', '123']) {
      testWidgets('Profile edit accepts $role social JSON $socialJson', (
        tester,
      ) async {
        final user = {
          ..._flatReaderProfile(),
          'role': role,
          'has_author_profile': role == 'author',
          'social_links': socialJson,
          'author_social_links': socialJson,
        };
        handler = (req, _) async {
          await writeJson(
            req,
            role == 'reader'
                ? user
                : {
                    'author': user,
                    'is_self': true,
                    'series': <dynamic>[],
                    'top_supporters': <dynamic>[],
                  },
          );
        };
        final auth = await buildSignedInProvider(user);
        final label = role == 'reader' ? 'Ubah Profil' : 'Ubah Profil';
        await tester.pumpWidget(
          wrapApp(
            tester,
            auth,
            role == 'reader'
                ? const ReaderProfileScreen(userId: 21)
                : const AuthorProfileScreen(authorId: 21),
          ),
        );
        await waitFor(tester, () => find.text(label).evaluate().isNotEmpty);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ErrorWidget), findsNothing);
        expect(find.byType(BottomSheet), findsOneWidget);
      });
    }
  }

  testWidgets(
    'Public ReaderProfileScreen hides Follow button and shows reader showcases',
    (tester) async {
      handler = (req, _) async {
        if (req.uri.path.endsWith('/reader/profile/10')) {
          await writeJson(req, {
            'user': {
              'id': 10,
              'name': 'Kim QC5 Reader',
              'username': 'kimqc5reader',
              'bio': 'Bio uji QC5',
              'level': 3,
              'exp_points': 240,
              'has_author_profile': true,
            },
            'badges': <dynamic>[],
            'following_count': 3,
            'followers_count': 0,
            'bookmarks_count': 7,
            'unlocked_count': 4,
            'following_authors': [
              {
                'id': 2,
                'pen_name': 'Aria Author',
                'name': 'Aria Author',
                'series_count': 3,
              },
            ],
            'has_author_profile': true,
            'is_self': false,
          });
          return;
        }
        await writeJson(req, {});
      };

      final auth = await buildSignedInProvider({
        'id': 1,
        'role': 'reader',
        'name': 'Viewer Reader',
      });
      await tester.pumpWidget(
        wrapApp(tester, auth, const ReaderProfileScreen(userId: 10)),
      );
      await waitFor(
        tester,
        () => find.text('Kim QC5 Reader').evaluate().isNotEmpty,
      );

      expect(find.text('Ikuti'), findsNothing);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('Lihat Profil Kreator'), findsOneWidget);
      expect(find.text('Kreator yang Diikuti'), findsOneWidget);
      expect(find.text('Aria Author'), findsOneWidget);
      expect(find.text('Pencapaian & Lencana'), findsOneWidget);
    },
  );

  testWidgets(
    'AuthorProfileScreen and ReaderProfileScreen render separated social links and respect is_visible',
    (tester) async {
      handler = (req, _) async {
        if (req.uri.path.endsWith('/reader/author/10/profile')) {
          await writeJson(req, {
            'author': {
              'id': 10,
              'pen_name': 'Kim Author Pena',
              'username': 'kimauthor',
              'author_bio': 'Bio khusus Kreator',
              'author_tier': 'silver',
              'author_social_links': {
                'instagram': {
                  'url': 'https://instagram.com/kimauthor',
                  'is_visible': true,
                },
                'wattpad': {
                  'url': 'https://wattpad.com/user/kimauthor',
                  'is_visible': true,
                },
                'tiktok': {
                  'url': 'https://tiktok.com/@kimauthor',
                  'is_visible': false,
                },
              },
              'followers_count': 12,
              'series_count': 2,
              'total_views': 500,
            },
            'series': <dynamic>[],
            'top_supporters': <dynamic>[],
            'is_following': false,
            'is_self': false,
          });
          return;
        }
        if (req.uri.path.endsWith('/reader/profile/10')) {
          await writeJson(req, {
            'id': 10,
            'name': 'Kim Reader Asli',
            'username': 'kimreader',
            'bio': 'Bio khusus Reader',
            'social_links': {
              'tiktok': {
                'url': 'https://tiktok.com/@kimreader',
                'is_visible': true,
              },
              'twitter': {'url': 'https://x.com/kimreader', 'is_visible': true},
              'instagram': {
                'url': 'https://instagram.com/kimreader_hidden',
                'is_visible': false,
              },
            },
            'level': 2,
            'exp_points': 120,
            'following_count': 4,
            'bookmarks_count': 2,
            'unlocked_count': 1,
            'badges': <dynamic>[],
            'following_authors': <dynamic>[],
            'has_author_profile': true,
            'is_self': false,
          });
          return;
        }
        await writeJson(req, {});
      };

      final auth = await buildSignedInProvider({
        'id': 1,
        'role': 'reader',
        'name': 'Viewer Reader',
      });

      // 1. Verify AuthorProfileScreen shows Author identity & visible Author social links only
      await tester.pumpWidget(
        wrapApp(tester, auth, const AuthorProfileScreen(authorId: 10)),
      );
      await waitFor(
        tester,
        () => find.text('Kim Author Pena').evaluate().isNotEmpty,
      );
      expect(find.text('Bio khusus Kreator'), findsOneWidget);
      expect(find.text('Kim Reader Asli'), findsNothing);
      expect(find.text('IG'), findsOneWidget);
      expect(find.text('Wattpad'), findsOneWidget);
      expect(find.text('TikTok'), findsNothing); // is_visible: false on Author

      // 2. Verify ReaderProfileScreen shows Reader identity & visible Reader social links only
      await tester.pumpWidget(
        wrapApp(tester, auth, const ReaderProfileScreen(userId: 10)),
      );
      await waitFor(
        tester,
        () => find.text('Kim Reader Asli').evaluate().isNotEmpty,
      );
      expect(find.text('Bio khusus Reader'), findsOneWidget);
      expect(find.text('Kim Author Pena'), findsNothing);
      expect(find.text('TikTok'), findsOneWidget);
      expect(find.text('X'), findsOneWidget);
      expect(find.text('IG'), findsNothing); // is_visible: false on Reader
      expect(find.text('Wattpad'), findsNothing); // belongs to Author only
    },
  );

  testWidgets(
    'SeriesDetailScreen displays Wattpad badge and reference card when source_url is present',
    (tester) async {
      handler = (req, _) async {
        if (req.uri.path.endsWith('/reader/series/88')) {
          await writeJson(req, {
            'id': 88,
            'title': 'AU Klasik Referensi Wattpad',
            'synopsis':
                'Sinopsis seri AU Classic dengan tautan ke cerita Wattpad.',
            'au_type': 'classic',
            'status': 'ongoing',
            'source_url': 'https://www.wattpad.com/story/88888888-au-klasik',
            'total_views': 350,
            'total_likes': 45,
            'author': {
              'id': 12,
              'name': 'Author Wattpad',
              'pen_name': 'Author Wattpad',
              'followers_count': 10,
            },
            'episodes': <dynamic>[],
          });
          return;
        }
        if (req.uri.path.endsWith('/reader/series/89')) {
          await writeJson(req, {
            'id': 89,
            'title': 'AU Klasik Tanpa Link',
            'synopsis': 'Sinopsis seri tanpa tautan eksternal.',
            'au_type': 'classic',
            'status': 'ongoing',
            'source_url': null,
            'author': {'id': 12, 'name': 'Author Wattpad'},
            'episodes': <dynamic>[],
          });
          return;
        }
        await writeJson(req, []);
      };

      final auth = await buildSignedInProvider({
        'id': 1,
        'role': 'reader',
        'name': 'Viewer Reader',
      });

      // 1. Series WITH Wattpad source_url
      await tester.pumpWidget(
        wrapApp(
          tester,
          auth,
          const SeriesDetailScreen(key: ValueKey(88), seriesId: 88),
        ),
      );
      await waitFor(
        tester,
        () => find.text('AU Klasik Referensi Wattpad').evaluate().isNotEmpty,
      );
      expect(find.byKey(const Key('series-source-url-badge')), findsOneWidget);
      expect(find.byKey(const Key('series-source-url-card')), findsOneWidget);
      expect(find.text('Baca Karya Referensi di Wattpad'), findsOneWidget);
      expect(find.text('Buka Wattpad'), findsOneWidget);

      // 2. Series WITHOUT source_url
      await tester.pumpWidget(
        wrapApp(
          tester,
          auth,
          const SeriesDetailScreen(key: ValueKey(89), seriesId: 89),
        ),
      );
      await waitFor(
        tester,
        () => find.text('AU Klasik Tanpa Link').evaluate().isNotEmpty,
      );
      expect(find.byKey(const Key('series-source-url-badge')), findsNothing);
      expect(find.byKey(const Key('series-source-url-card')), findsNothing);
    },
  );
}
