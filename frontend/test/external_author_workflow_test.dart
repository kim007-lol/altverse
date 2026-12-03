import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/author/screens/modern_external_episode_screen.dart';
import 'package:au_reader/features/author/widgets/episode_music_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response reply(Object data, {int status = 200, String message = ''}) =>
    http.Response(
      jsonEncode({'success': status < 400, 'data': data, 'message': message}),
      status,
      headers: {'content-type': 'application/json'},
    );

class AudioFilePicker extends FilePicker {
  AudioFilePicker(this.path);
  final String path;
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
  }) async => FilePickerResult([
    PlatformFile(name: 'Lagu uji.mp3', path: path, size: 4),
  ]);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dotenv.testLoad(fileInput: 'API_BASE_URL=https://author.test/api/v1');
    await ApiService().clearToken();
  });
  tearDown(() async {
    ApiService.setClientForTesting(null);
    await ApiService().clearToken();
    dotenv.clean();
  });

  testWidgets('editing waits for owned source and sends its exact revision', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    Map<String, dynamic>? patch;
    ApiService.setClientForTesting(
      MockClient((request) async {
        if (request.method == 'GET') return pending.future;
        patch = jsonDecode(request.body) as Map<String, dynamic>;
        return reply({
          'id': 8,
          'external_revision': 5,
          'external_review_status': 'pending_review',
        });
      }),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: ModernExternalEpisodeScreen(
          seriesId: 1,
          episodeId: 8,
          initialTitle: 'Lama',
          initialUrl: 'https://story.pages.dev/old',
        ),
      ),
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).first).enabled,
      isFalse,
    );
    pending.complete(
      reply({
        'id': 8,
        'title': 'Cerita',
        'external_url': 'https://story.pages.dev/chapter/#ending',
        'external_revision': 4,
        'coin_price': 2,
        'external_review_status': 'approved',
      }),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Judul episode'),
      'Cerita baru',
    );
    await tester.ensureVisible(find.text('Simpan draf tautan'));
    await tester.tap(find.text('Simpan draf tautan'));
    await tester.pumpAndSettle();
    expect(patch?['expected_external_revision'], 4);
    expect(patch?['external_url'], 'https://story.pages.dev/chapter/#ending');
    expect(patch?['title'], 'Cerita baru');
  });

  testWidgets(
    'load failure blocks save and offers retry without replacing input',
    (tester) async {
      var attempts = 0;
      ApiService.setClientForTesting(
        MockClient((request) async {
          attempts++;
          return attempts == 1
              ? reply({}, status: 403, message: 'Akses episode ditolak.')
              : reply({
                  'id': 8,
                  'title': 'Pulih',
                  'external_url': 'https://story.pages.dev/',
                  'external_revision': 2,
                  'coin_price': 0,
                  'external_review_status': 'approved',
                });
        }),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: ModernExternalEpisodeScreen(seriesId: 1, episodeId: 8),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Akses episode ditolak.'), findsOneWidget);
      expect(find.text('Muat ulang episode'), findsOneWidget);
      await tester.tap(find.text('Muat ulang episode'));
      await tester.pumpAndSettle();
      expect(find.text('Pulih'), findsOneWidget);
    },
  );

  testWidgets('late music refresh preserves a typed URL and title', (
    tester,
  ) async {
    final pending = Completer<http.Response>();
    ApiService.setClientForTesting(MockClient((_) => pending.future));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: EpisodeMusicPicker(episodeId: 8)),
        ),
      ),
    );
    await tester.tap(find.text('Musik latar'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.widgetWithText(TextField, 'URL musik HTTPS'),
      'https://music.example/new.mp3',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Judul musik (opsional)'),
      'Musik baru',
    );
    pending.complete(
      reply({'music_path': 'episodes/music/old.mp3', 'music_title': 'Lama'}),
    );
    await tester.pumpAndSettle();
    expect(find.text('https://music.example/new.mp3'), findsOneWidget);
    expect(find.text('Musik baru'), findsOneWidget);
  });

  testWidgets(
    'failed music refresh offers retry instead of showing an empty saved state',
    (tester) async {
      var requests = 0;
      ApiService.setClientForTesting(
        MockClient(
          (_) async => ++requests == 1
              ? reply({}, status: 403, message: 'Coba lagi nanti.')
              : reply({
                  'music_path': 'episodes/music/existing.mp3',
                  'music_title': 'Tersimpan',
                }),
        ),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: EpisodeMusicPicker(episodeId: 8),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Musik latar'));
      await tester.pumpAndSettle();
      expect(find.text('Muat ulang musik'), findsOneWidget);
      await tester.tap(find.text('Muat ulang musik'));
      await tester.pumpAndSettle();
      expect(find.text('episodes/music/existing.mp3'), findsOneWidget);
      expect(find.text('Tersimpan'), findsOneWidget);
    },
  );

  testWidgets(
    'create external draft preserves source route and stays pending review',
    (tester) async {
      Map<String, dynamic>? created;
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.method == 'GET') return reply({});
          created = jsonDecode(request.body) as Map<String, dynamic>;
          return reply({
            'id': 9,
            'external_revision': 1,
            'external_review_status': 'pending_review',
          });
        }),
      );
      await tester.pumpWidget(
        const MaterialApp(home: ModernExternalEpisodeScreen(seriesId: 1)),
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Judul episode'),
        'Cerita Baru',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Tautan cerita HTTPS'),
        'https://story.pages.dev/path/#scene',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Harga koin (0 = gratis)'),
        '000',
      );
      await tester.ensureVisible(find.text('Simpan draf tautan'));
      await tester.tap(find.text('Simpan draf tautan'));
      await tester.pumpAndSettle();
      expect(created?['modern_source_type'], 'external_link');
      expect(created?['external_url'], 'https://story.pages.dev/path/#scene');
      expect(created?.containsKey('expected_external_revision'), isFalse);
      await tester.scrollUntilVisible(
        find.text('Status sumber: Menunggu peninjauan'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Status sumber: Menunggu peninjauan'), findsOneWidget);
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Terbitkan episode'),
      );
      expect(button.onPressed, isNull);
      expect(
        find.text('Simpan perubahan sebelum menerbitkan episode.'),
        findsNothing,
      );
    },
  );

  testWidgets('rejected source shows the review reason to its author', (
    tester,
  ) async {
    ApiService.setClientForTesting(
      MockClient(
        (_) async => reply({
          'id': 8,
          'title': 'Perlu revisi',
          'external_url': 'https://story.pages.dev/',
          'external_revision': 2,
          'coin_price': 0,
          'external_review_status': 'rejected',
          'external_review_reason':
              'Tautan belum membuka cerita. Gunakan tautan publik bab yang benar.',
        }),
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: ModernExternalEpisodeScreen(seriesId: 1, episodeId: 8),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('Catatan peninjauan:'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining('Gunakan tautan publik bab yang benar.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'music URL save, friendly failure, and removal use episode metadata',
    (tester) async {
      final patches = <Map<String, dynamic>>[];
      var reject = true;
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.method == 'GET') {
            return reply({'music_path': '', 'music_title': ''});
          }
          patches.add(jsonDecode(request.body) as Map<String, dynamic>);
          return reject
              ? reply(
                  {},
                  status: 422,
                  message: 'Musik belum didukung. Pilih audio lain.',
                )
              : reply({'id': 8});
        }),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: EpisodeMusicPicker(episodeId: 8),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Musik latar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'URL musik HTTPS'),
        'https://music.example/song.mp3',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Judul musik (opsional)'),
        'Lagu',
      );
      await tester.tap(find.text('Simpan musik'));
      await tester.pumpAndSettle();
      expect(
        find.text('Musik belum didukung. Pilih audio lain.'),
        findsOneWidget,
      );
      expect(find.text('https://music.example/song.mp3'), findsOneWidget);
      reject = false;
      await tester.tap(find.text('Simpan musik'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus musik'));
      await tester.pumpAndSettle();
      expect(patches.last, {'music_path': '', 'music_title': ''});
      expect(find.text('Hapus musik'), findsNothing);
    },
  );

  testWidgets(
    'selected audio uploads then attaches its returned path to the episode',
    (tester) async {
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('altverse-music-test-'),
      );
      final file = File('${dir!.path}/track.mp3');
      await tester.runAsync(() => file.writeAsBytes([73, 68, 51, 0]));
      FilePicker? previous;
      try {
        previous = FilePicker.platform;
      } catch (_) {}
      FilePicker.platform = AudioFilePicker(file.path);
      addTearDown(() async {
        if (previous != null) FilePicker.platform = previous;
        await dir.delete(recursive: true);
      });
      final attached = Completer<Map<String, dynamic>>();
      var uploaded = false;
      ApiService.setClientForTesting(
        MockClient((request) async {
          if (request.method == 'GET') return reply({});
          if (request.url.path.endsWith('/author/uploads/media')) {
            uploaded = true;
            expect(request.body, contains('name="kind"'));
            expect(request.body, contains('music'));
            return reply({'path': 'episodes/music/track.mp3'});
          }
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (!attached.isCompleted) attached.complete(body);
          return reply({'id': 8});
        }),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: EpisodeMusicPicker(episodeId: 8),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Musik latar'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Unggah audio'));
        try {
          await attached.future.timeout(const Duration(seconds: 2));
        } on TimeoutException {
          /* asserted below */
        }
      });
      await tester.pumpAndSettle();
      expect(uploaded, isTrue);
      expect(await attached.future, {
        'music_path': 'episodes/music/track.mp3',
        'music_title': 'Lagu uji',
      });
    },
  );
}
