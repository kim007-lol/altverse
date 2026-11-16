import 'dart:convert';
import 'dart:io';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/reader/screens/author_profile_screen.dart';
import 'package:au_reader/features/reader/screens/following_screen.dart';
import 'package:au_reader/features/reader/screens/reader_profile_screen.dart';
import 'package:au_reader/features/reader/screens/series_detail_screen.dart';
import 'package:flutter/material.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpServer server;
  late Future<void> Function(HttpRequest req, String body) handler;

  setUp(() async {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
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

  Widget wrapApp(WidgetTester tester, AuthProvider auth, Widget child) {
    tester.view.physicalSize = const Size(1000, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: MaterialApp(
        theme: AppTheme.buildTheme(
          preset: AppThemePreset.popPanel,
          brightness: Brightness.light,
        ),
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
    expect(find.text('Unfollow'), findsOneWidget);

    await tester.tap(find.text('Unfollow'));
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
    await waitFor(tester, () => find.text('Rina Pembaca').evaluate().isNotEmpty);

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

    expect(find.text('Follow'), findsNothing);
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

    expect(find.text('Follow'), findsOneWidget);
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

    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('Lihat & Kelola Followers (5)'), findsOneWidget);
  });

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

      expect(find.text('Follow'), findsNothing);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('Lihat Profil Kreator'), findsOneWidget);
      expect(find.text('Kreator yang Diikuti'), findsOneWidget);
      expect(find.text('Aria Author'), findsOneWidget);
      expect(find.text('Achievements & Badges'), findsOneWidget);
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
              'twitter': {
                'url': 'https://x.com/kimreader',
                'is_visible': true,
              },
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
            'synopsis': 'Sinopsis seri AU Classic dengan tautan ke cerita Wattpad.',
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
            'author': {
              'id': 12,
              'name': 'Author Wattpad',
            },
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
