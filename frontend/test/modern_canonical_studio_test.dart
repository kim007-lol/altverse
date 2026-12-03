import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/features/author/modern/modern_document.dart';
import 'package:au_reader/features/author/modern/modern_editors.dart';
import 'package:au_reader/features/author/screens/modern_studio_screen.dart';
import 'package:au_reader/features/reader/widgets/modern_story_runtime.dart';
import 'package:au_reader/features/reader/widgets/modern_phone_player.dart';

Map<String, dynamic> fixture() => {
  'format_version': 2,
  'extension': {'keep': true},
  'phone': {
    'format_version': 2,
    'meta': {'title': 'Malam', 'future_meta': 0},
    'device': {
      'owner': 'nara',
      'start_minute': 0,
      'appearance': 'dark',
      'allow_reader_name': false,
      'home_screen': {
        'apps': ['chat', 'notes'],
        'dock': [],
        'hidden': ['music'],
      },
      'future_device': ['safe'],
    },
    'characters': {
      'owner': {'id': 'nara', 'name': 'Nara', 'role': 'owner'},
      'people': [
        {'id': 'juno', 'name': 'Juno'},
      ],
    },
    'apps': {
      'notes': [
        {'id': 'note_end', 'title': 'Pulang', 'body': 'Akhir catatan'},
      ],
      'chat': {
        'conversations': {
          'juno': [
            {'sender': 'them', 'text': 'Pesan arsip'},
          ],
        },
      },
      'future_app': {
        'nested': [false, 0, null],
      },
    },
  },
  'script': {
    'format_version': 2,
    'revision': 4,
    'future_script': {'keep': 'yes'},
    'flow': {
      'playback': 'manual',
      'start': 'start',
      'single_ending': false,
      'scenes': [
        {
          'id': 'start',
          'type': 'choice',
          'contact': 'juno',
          'messages': [
            {
              'sender': 'them',
              'text': 'Pesan pertama',
              'future_message': {'keep': 1},
            },
            {'sender': 'me', 'text': 'Pesan kedua'},
          ],
          'choices': [
            {
              'text': 'Telepon',
              'to': 'call',
              'point': 3,
              'responses': [
                {'sender': 'them', 'text': 'Balasan satu'},
                {'sender': 'me', 'text': 'Balasan dua'},
              ],
            },
            {'text': 'Catatan', 'to': 'quiet', 'point': 0},
          ],
        },
        {
          'id': 'call',
          'type': 'call',
          'contact': 'juno',
          'text': 'Dialog panggilan',
          'next': 'good',
        },
        {
          'id': 'quiet',
          'type': 'chat',
          'messages': [
            {'sender': 'them', 'text': 'Jalur sunyi'},
          ],
          'next': 'quiet_end',
        },
      ],
      'endings': {
        'good': {
          'title': 'Akhir telepon',
          'summary': 'Sampai rumah',
          'lines': [
            ['Juno', 'Tunggu aku'],
          ],
          'min_points': 3,
        },
        'quiet_end': {
          'title': 'Akhir catatan',
          'presentation': 'note',
          'target': 'note_end',
          'min_points': 0,
          'max_points': 2,
        },
      },
    },
  },
};

class FakeModernApi extends ModernStudioApi {
  FakeModernApi(this.document);
  Map<String, dynamic> document;
  Map<String, dynamic>? saved;
  int revision = 4;
  bool conflict = false;
  int publishCalls = 0;
  ApiResponse? saveFailure;
  String? cloneMode;
  @override
  Future<ApiResponse> duplicate(int id, String mode, String title) async {
    cloneMode = mode;
    final doc = modernCopy(document);
    if (mode == 'continuation') {
      doc['script'] = {
        'format_version': 2,
        'flow': {'start': '', 'scenes': <dynamic>[]},
      };
    }
    document = doc;
    revision = 0;
    return ApiResponse(
      success: true,
      message: 'ok',
      data: {
        'episode_id': 99,
        'series_id': 1,
        'studio': {'document': doc, 'revision': 0, 'published_revision': 0},
      },
    );
  }

  @override
  Future<ApiResponse> load(int id) async => ApiResponse(
    success: true,
    message: 'ok',
    data: {
      'data': {
        'document': document,
        'revision': revision,
        'published_revision': 3,
      },
    },
  );
  @override
  Future<ApiResponse> save(
    int id,
    Map<String, dynamic> value,
    int expected,
  ) async {
    if (conflict || expected != revision) {
      return ApiResponse(success: false, message: 'conflict', statusCode: 409);
    }
    if (saveFailure != null) return saveFailure!;
    saved = modernCopy(value);
    document = modernCopy(value);
    revision++;
    return ApiResponse(
      success: true,
      message: 'ok',
      data: {
        'data': {
          'document': document,
          'revision': revision,
          'published_revision': 3,
        },
      },
    );
  }

  @override
  Future<ApiResponse> publish(int id, int expectedRevision) async {
    expect(expectedRevision, revision);
    publishCalls++;
    return ApiResponse(success: true, message: 'ok');
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('canonical no-op and one-field edit preserve every unknown field', () {
    final raw = fixture();
    final doc = ModernDocument(raw);
    expect(doc.json, raw);
    doc.setPhone('meta', {...modernMap(doc.phone['meta']), 'title': 'Baru'});
    final expected = modernCopy(raw);
    modernMap(modernMap(expected['phone'])['meta'])['title'] = 'Baru';
    expect(doc.json, expected);
    expect(doc.validate(), isEmpty);
  });
  test(
    'legacy conversion retains extensions and explicit false and midnight',
    () {
      final doc = ModernDocument.fromLegacy(
        {
          'story_clock': '00:00',
          'allow_reader_name': false,
          'future': 'keep',
          'notes': [
            {'id': 'n', 'body': 'saved'},
          ],
        },
        {
          'checkpoints': [
            {
              'id': 1,
              'scenes': [
                {'type': 'chat', 'text': 'Legacy', 'future': 7},
              ],
            },
          ],
          'extension': true,
        },
      );
      expect(doc.phone['future'], 'keep');
      expect(doc.device['start_minute'], 0);
      expect(doc.device['allow_reader_name'], false);
      expect(doc.script['extension'], true);
      expect(modernReaderPhone(doc.phone)['story_clock'], '00:00');
    },
  );
  test(
    'draft storage isolates accounts and keeps complete revision document',
    () async {
      final a = ModernDraftStore('a', 8), b = ModernDraftStore('b', 8);
      await a.save(ModernDocument(fixture()), 4);
      expect(await b.load(), isNull);
      final loaded = await a.load();
      expect(loaded?['revision'], 4);
      expect(loaded?['document'], fixture());
      await a.keepRecoveryCopy();
      await a.clear();
      expect(await a.load(), isNull);
    },
  );
  test(
    'messages gate choices, ordered responses precede target, call gates ending',
    () {
      final rt = ModernStoryRuntime(modernMap(fixture()['script']));
      expect(rt.canChoose, false);
      rt.choose(0);
      expect(rt.points, 0);
      rt.reveal();
      expect(rt.visibleMessages.single['text'], 'Pesan pertama');
      rt.reveal();
      expect(rt.canChoose, true);
      rt.choose(0);
      expect(rt.points, 3);
      expect(rt.sceneId, 'start');
      rt.reveal();
      expect(rt.history.last['text'], 'Balasan satu');
      rt.reveal();
      expect(rt.history.last['text'], 'Balasan dua');
      rt.reveal();
      expect(rt.sceneId, 'call');
      rt.reveal();
      expect(rt.sceneId, 'call');
      rt.acceptGate();
      rt.reveal();
      expect(rt.finished, true);
      expect(rt.ending?['title'], 'Akhir telepon');
    },
  );
  test(
    'graph state restores response queue and score without replay or duplication',
    () {
      final rt = ModernStoryRuntime(modernMap(fixture()['script']));
      rt.reveal();
      rt.reveal();
      rt.choose(0);
      rt.reveal();
      final saved = jsonDecode(jsonEncode(rt.snapshot()));
      final restored = ModernStoryRuntime(modernMap(fixture()['script']));
      expect(restored.restore(saved), true);
      expect(restored.points, 3);
      restored.reveal();
      expect(
        restored.history.where((m) => m['text'] == 'Balasan satu').length,
        1,
      );
      restored.reveal();
      expect(restored.sceneId, 'call');
    },
  );
  test(
    'legacy checkpoint runtime conversion never mutates original script',
    () {
      final raw = {
        'checkpoints': [
          {
            'scenes': [
              {
                'type': 'chat',
                'text': 'A',
                'options': ['B'],
              },
              {'type': 'ending', 'text': 'Tamat'},
            ],
          },
        ],
      };
      final before = jsonEncode(raw);
      final rt = ModernStoryRuntime(raw);
      rt.reveal();
      expect(rt.canChoose, true);
      rt.choose(0);
      rt.reveal();
      expect(rt.finished, true);
      expect(jsonEncode(raw), before);
    },
  );
  test('legacy tweet scenes retain the post-on-X action gate', () {
    final runtime = ModernStoryRuntime({
      'format_version': 2,
      'flow': {
        'start': 'old-post',
        'scenes': [
          {
            'id': 'old-post',
            'type': 'tweet',
            'text': 'Post lama',
            'next': 'done',
          },
          {'id': 'done', 'type': 'ending'},
        ],
      },
    });
    expect(runtime.type, 'post_on_x');
    runtime.reveal();
    expect(runtime.allMessagesShown, isTrue);
    expect(runtime.requiresGate, isTrue);
    runtime.reveal();
    expect(runtime.sceneId, 'old-post');
    expect(runtime.acceptGate('Post pembaca'), isTrue);
    runtime.reveal();
    expect(runtime.finished, isTrue);
  });
  testWidgets(
    'studio loads canonical graph and no-op save preserves all fields',
    (tester) async {
      final api = FakeModernApi(fixture());
      await tester.pumpWidget(
        MaterialApp(
          home: ModernStudioScreen(
            seriesId: 1,
            episodeId: 8,
            episodeTitle: 'Malam',
            api: api,
            accountId: 'a',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1. Detail cerita'), findsOneWidget);
      expect(find.text('4. Coba baca'), findsOneWidget);
      await tester.tap(find.text('Simpan draf'));
      await tester.pumpAndSettle();
      expect(api.saved, fixture());
      expect(api.publishCalls, 0);
    },
  );
  testWidgets('conflict retains local canonical draft and does not publish', (
    tester,
  ) async {
    final api = FakeModernApi(fixture())..conflict = true;
    await tester.pumpWidget(
      MaterialApp(
        home: ModernStudioScreen(
          seriesId: 1,
          episodeId: 8,
          episodeTitle: 'Malam',
          api: api,
          accountId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan draf'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Konflik revisi'), findsOneWidget);
    expect((await ModernDraftStore('a', 8).load())?['document'], fixture());
    expect(api.publishCalls, 0);
  });
  testWidgets('empty continuation can be saved but cannot be published', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 960);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final doc = ModernDocument(fixture())
      ..setScript('flow', {'start': '', 'scenes': <dynamic>[]});
    final api = FakeModernApi(doc.json);
    await tester.pumpWidget(
      MaterialApp(
        home: ModernStudioScreen(
          seriesId: 1,
          episodeId: 8,
          episodeTitle: 'Lanjutan',
          api: api,
          accountId: 'a',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan draf'));
    await tester.pumpAndSettle();
    expect(api.saved, doc.json);
    await tester.tap(find.text('5. Terbitkan'));
    await tester.pumpAndSettle();
    final publish = find.ancestor(
      of: find.text('Perbarui versi terbit'),
      matching: find.byWidgetPredicate((widget) => widget is FilledButton),
    );
    expect(tester.widget<FilledButton>(publish).onPressed, isNull);
    expect(api.publishCalls, 0);
    await tester.tap(find.widgetWithText(TextButton, 'Perbaiki').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('modern_add_scene')), findsOneWidget);
  });

  testWidgets(
    'quota failure shows the limit and preserves the unsaved document',
    (tester) async {
      const message =
          'Akun gratis dibatasi maksimal 15 adegan per episode AU Modern.';
      final api = FakeModernApi(fixture())
        ..saveFailure = ApiResponse(
          success: false,
          message: message,
          statusCode: 403,
        );
      await tester.pumpWidget(
        MaterialApp(
          home: ModernStudioScreen(
            seriesId: 1,
            episodeId: 8,
            episodeTitle: 'Malam',
            api: api,
            accountId: 'a',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan draf'));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect((await ModernDraftStore('a', 8).load())?['document'], fixture());
      expect(api.publishCalls, 0);
    },
  );
  testWidgets(
    'canonical reader shows nested messages before choices and correct ending',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = fixture();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModernPhonePlayer(
              seriesId: 1,
              episodeId: 8,
              phoneConfig: modernMap(data['phone']),
              auScript: modernMap(data['script']),
              isTestRig: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('BYPASS PIN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      expect(find.text('Telepon'), findsNothing);
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      expect(find.text('Pesan pertama'), findsOneWidget);
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      expect(find.text('Pesan kedua'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('choice_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      expect(find.text('Jalur sunyi'), findsOneWidget);
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      expect(find.text('Akhir catatan'), findsNWidgets(2));
      expect(find.text('Pulang'), findsOneWidget);
    },
  );
  testWidgets('canonical app action scenes consume their authored content', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final type in [
      'bank',
      'youtube',
      'shopee',
      'mail',
      'write_note',
      'post_on_x',
    ]) {
      final data = fixture();
      final script = <String, dynamic>{
        'format_version': 2,
        'flow': {
          'playback': 'manual',
          'start': 'action',
          'scenes': [
            {
              'id': 'action',
              'type': type,
              'title': 'Aksi $type',
              'text': 'Isi $type',
              'mail': {'subject': 'Isi mail', 'body': 'Surat'},
            },
          ],
        },
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModernPhonePlayer(
              key: ValueKey(type),
              seriesId: 1,
              phoneConfig: modernMap(data['phone']),
              auScript: script,
              isTestRig: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('BYPASS PIN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      expect(
        find.text('Isi $type'),
        findsWidgets,
        reason: 'Scene $type harus menampilkan isi penulis.',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });
  test(
    'publish validation rejects empty stories, choice labels, and incomplete media',
    () {
      final empty = ModernDocument(fixture());
      final emptyFlow = empty.flow;
      emptyFlow['scenes'] = <dynamic>[];
      emptyFlow['start'] = '';
      empty.setScript('flow', emptyFlow);
      expect(empty.validate(), isEmpty);
      expect(
        empty.validate(forPublish: true),
        contains('Tambahkan minimal satu adegan sebelum menerbitkan.'),
      );

      final choice = ModernDocument(fixture());
      final choiceFlow = choice.flow;
      choiceFlow['scenes'] = [
        {
          'id': 'choice',
          'type': 'choice',
          'choices': [
            {'text': '   ', 'to': ''},
          ],
        },
        {'id': 'ending', 'type': 'ending', 'text': 'Selesai'},
      ];
      choiceFlow['start'] = 'choice';
      choice.setScript('flow', choiceFlow);
      expect(
        choice
            .validate(forPublish: true)
            .any((e) => e.contains('teks pilihan')),
        isTrue,
      );
      expect(
        choice.validate(forPublish: true),
        contains(contains('belum punya tujuan')),
      );

      final call = ModernDocument(fixture());
      final callFlow = call.flow;
      callFlow['scenes'] = [
        {'id': 'call', 'type': 'call', 'audio_url': 'audio/call.mp3'},
      ];
      callFlow['start'] = 'call';
      call.setScript('flow', callFlow);
      expect(call.validate(forPublish: true), isEmpty);
    },
  );
  test(
    'an empty photo alias cannot hide the image or accept an empty gate',
    () {
      final doc = ModernDocument(fixture())
        ..setScript('flow', {
          'start': 'photo',
          'scenes': [
            {'id': 'photo', 'type': 'send_photo', 'photo': '   '},
          ],
        });
      expect(doc.validate(forPublish: true), contains(contains('pilih foto')));
      expect(ModernStoryRuntime(doc.script).acceptGate(''), isFalse);

      doc.scenes.single['image_url'] = 'assets/ticket.jpg';
      expect(doc.validate(forPublish: true), isEmpty);
      final runtime = ModernStoryRuntime(doc.script);
      expect(runtime.acceptGate('assets/other.jpg'), isFalse);
      expect(runtime.acceptGate('assets/ticket.jpg'), isTrue);
    },
  );
  test(
    'phone visibility resolves aliases for grid, dock, and separate chat apps',
    () {
      final phone = <String, dynamic>{
        'device': {
          'chat_app': 'whatsapp',
          'secondary_chat_app': 'line',
          'home_screen': {
            'hidden': ['x'],
          },
        },
        'app_status': {
          'notes': 'hidden',
          'messages': 'locked',
          'line': 'active',
        },
      };
      expect(modernAppHidden(phone, 'notes'), isTrue);
      expect(modernAppHidden(phone, 'social'), isTrue);
      expect(modernAppStatus(phone, 'whatsapp'), 'locked');
      expect(modernAppStatus(phone, 'line'), 'active');
      phone['app_status'] = {'chat': 'active', 'messages': 'locked'};
      expect(modernAppStatus(phone, 'whatsapp'), 'active');
      phone['device'] = {
        ...modernMap(phone['device']),
        'home_screen': {
          'apps': ['social', 'notes'],
          'hidden': ['x'],
        },
      };
      final activated = modernUpdateAppStatus(phone, 'social', 'active');
      expect(modernAppStatus(activated, 'social'), 'active');
      expect(
        modernList(
          modernMap(modernMap(activated['device'])['home_screen'])['hidden'],
        ),
        isEmpty,
      );
    },
  );

  testWidgets('photo gate offers scene upload even when album is empty', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final doc = ModernDocument(fixture())
      ..setScript('flow', {
        'start': '',
        'playback': 'manual',
        'scenes': [
          {
            'id': 'send',
            'type': 'send_photo',
            'photo': '',
            'image_url': 'assets/ticket.jpg',
          },
        ],
      });
    doc.apps['photos'] = {'sections': <dynamic>[]};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ModernPhonePlayer(
            seriesId: 1,
            episodeId: 8,
            phoneConfig: doc.phone,
            auScript: doc.script,
            isTestRig: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('BYPASS PIN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka Galeri'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gallery_0')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Kirim foto'));
    await tester.pumpAndSettle();
    expect(find.text('Tindakan selesai.'), findsOneWidget);
  });
  test('empty call is rejected for preview and legacy cast is not dropped', () {
    final doc = ModernDocument(fixture());
    final flow = doc.flow;
    flow['scenes'] = [
      {'id': 'c', 'type': 'call', 'text': ''},
    ];
    flow['start'] = 'c';
    doc.setScript('flow', flow);
    expect(doc.validate().any((e) => e.contains('dialog panggilan')), isTrue);
    final legacy = ModernDocument.fromLegacy(
      {},
      {},
      characters: [
        {'name': 'Nara', 'role': 'owner'},
        {'name': 'Juno', 'role': 'contact'},
      ],
    );
    expect(legacy.cast.length, 2);
    expect(legacy.cast.map((c) => c['id']), containsAll(['Nara', 'Juno']));
  });
  test(
    'unfinished PIN remains draftable and errors identify the exact scene',
    () {
      final doc = ModernDocument(fixture());
      doc.device['passcode'] = '12';
      expect(doc.validate(), isEmpty);
      expect(doc.validate(forPublish: true), contains(contains('Kode buka')));
      doc.device.remove('passcode');
      doc.scenes[1]['text'] = '';
      final issue = doc.issues(forPublish: true).single;
      expect(issue.sceneId, 'call');
      expect(issue.step, 2);
      expect(issue.section, 'Adegan');
    },
  );
  testWidgets(
    'branch insertion rewrites only its choice edge and retains continuation',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var flow = modernCopy(modernMap(fixture()['script'])['flow']);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) => SingleChildScrollView(
                child: ModernFlowComposer(
                  flow: flow,
                  cast: const [],
                  onChanged: (v) => set(() => flow = v),
                ),
              ),
            ),
          ),
        ),
      );
      final insert = find.text('Tambah adegan setelah balasan ini').first;
      await tester.ensureVisible(insert);
      await tester.tap(insert);
      await tester.pumpAndSettle();
      final scenes = modernList(flow['scenes']).map(modernMap).toList();
      expect(scenes.length, 4);
      final added = scenes[1];
      expect(added['next'], 'call');
      final choices = modernList(scenes.first['choices']);
      expect(modernMap(choices[0])['to'], added['id']);
      expect(modernMap(choices[1])['to'], 'quiet');
    },
  );
  testWidgets(
    'message insert below preserves adjacent messages and extension fields',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      dynamic messages = [
        {'sender': 'them', 'text': 'Satu', 'extension': 9},
        {'sender': 'me', 'text': 'Dua'},
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) => SingleChildScrollView(
                child: ModernContentEditor(
                  name: 'messages',
                  value: messages,
                  onChanged: (v) => set(() => messages = v),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Sisipkan di bawah').first);
      await tester.pumpAndSettle();
      expect(messages.length, 3);
      expect(messages[0]['extension'], 9);
      expect(messages[2]['text'], 'Dua');
      expect(messages[1]['sender'], 'them');
    },
  );

  testWidgets(
    'utility apps render inbox, article details, weather, music and dated agenda on narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final phone = modernMap(fixture()['phone']);
      modernMap(phone['device'])['home_screen'] = {
        'apps': ['mail', 'browser', 'weather', 'music', 'calendar'],
        'dock': [],
      };
      phone['apps'] = {
        'mail': [
          {
            'from': 'Juno',
            'to': 'Nara',
            'subject': 'Jadwal kereta',
            'body': 'Berangkat pukul tujuh.',
            'unread': true,
            'date': '2026-11-16',
          },
        ],
        'browser': {
          'articles': [
            {
              'title': 'Menara terakhir',
              'source': 'Kabar kota',
              'date': '16 November',
              'body': 'Isi artikel lengkap.',
            },
          ],
          'searches': ['jadwal kereta'],
        },
        'weather': {
          'city': 'Bandung',
          'temperature': 24,
          'condition': 'Hujan',
          'summary': 'Hujan menjelang sore',
          'hourly': [
            {'time': '19:00', 'temperature': 23, 'condition': 'Hujan'},
          ],
          'daily': [
            {'date': 'Senin', 'low': 20, 'high': 25},
          ],
          'humidity': 83,
        },
        'music': {
          'title': 'Perjalanan pulang',
          'tracks': [
            {
              'title': 'Lampu stasiun',
              'artist': 'Ruang',
              'duration': '3:20',
              'audio_url': '',
            },
          ],
        },
        'calendar': {
          'year': 2026,
          'month': 11,
          'events': [
            {
              'title': 'Jemput Juno',
              'date': '2026-11-16',
              'time': '19:00',
              'all_day': false,
              'description': 'Pintu utara.',
            },
          ],
        },
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModernPhonePlayer(
              seriesId: 1,
              phoneConfig: phone,
              auScript: modernMap(fixture()['script']),
              isTestRig: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('BYPASS PIN'));
      await tester.pumpAndSettle();
      Future<void> home() async {
        await tester.tap(find.byTooltip('Home').first);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Mail'));
      await tester.pumpAndSettle();
      expect(find.text('Kotak masuk'), findsOneWidget);
      await tester.tap(find.text('Jadwal kereta'));
      await tester.pumpAndSettle();
      expect(find.text('Dari: Juno'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      await home();
      await tester.tap(find.text('Safari'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Menara terakhir'));
      await tester.pumpAndSettle();
      expect(find.text('Isi artikel lengkap.'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      await home();
      await tester.tap(find.text('Weather'));
      await tester.pumpAndSettle();
      expect(find.text('Bandung'), findsOneWidget);
      expect(find.text('24°'), findsOneWidget);
      await home();
      await tester.tap(find.text('Music'));
      await tester.pumpAndSettle();
      expect(find.text('Lampu stasiun'), findsOneWidget);
      expect(find.byTooltip('Putar Lampu stasiun'), findsOneWidget);
      await home();
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      expect(find.text('11 / 2026'), findsOneWidget);
      expect(find.text('Jemput Juno'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'shared Web graph snapshot restores without duplicate messages or points',
    () {
      final runtime = ModernStoryRuntime(modernMap(fixture()['script']));
      final web = {
        'scene_id': 'start',
        'message_index': 2,
        'points': 3,
        'finished': false,
        'ending_id': '',
        'pending_target': 'call',
        'responses': [
          {'sender': 'me', 'text': 'Balasan dua'},
        ],
        'history': [
          {'text': 'Pesan pertama', 'sender': 'them', 'scene_id': 'start'},
          {'text': 'Pesan kedua', 'sender': 'me', 'scene_id': 'start'},
          {'text': 'Telepon', 'sender': 'me', 'scene_id': 'start'},
          {'text': 'Balasan satu', 'sender': 'them', 'scene_id': 'start'},
        ],
        'choices': {'start': 0},
        'gate_accepted': <String>[],
      };
      expect(runtime.restore(web), true);
      expect(runtime.visibleMessages.length, 4);
      expect(runtime.canChoose, false);
      runtime.choose(0);
      expect(runtime.points, 3);
      runtime.reveal();
      expect(runtime.history.last['text'], 'Balasan dua');
      runtime.reveal();
      expect(runtime.sceneId, 'call');
      expect(runtime.snapshot()['choices'], {'start': 0});
      expect(runtime.snapshot()['gate_accepted'], isA<List>());
    },
  );
  test(
    'reader action gates reject empty or wrong values and accept correct payloads',
    () {
      for (final type in [
        'write_note',
        'post_on_x',
        'mail',
        'note_unlock',
        'send_photo',
        'call',
        'facetime',
      ]) {
        final runtime = ModernStoryRuntime({
          'flow': {
            'start': 'g',
            'scenes': [
              {
                'id': 'g',
                'type': type,
                'unlock_code': 'Bulan',
                'photo': 'photo-correct',
                'next': 'end',
              },
              {'id': 'end', 'type': 'ending'},
            ],
          },
        });
        runtime.reveal();
        expect(runtime.sceneId, 'g', reason: type);
        if (['write_note', 'post_on_x', 'mail'].contains(type)) {
          expect(runtime.acceptGate(''), false);
          expect(runtime.acceptGate('Isi pembaca'), true);
        } else if (type == 'note_unlock') {
          expect(runtime.acceptGate('salah'), false);
          expect(runtime.acceptGate(' bulan '), true);
        } else if (type == 'send_photo') {
          expect(runtime.acceptGate('photo-wrong'), false);
          expect(runtime.acceptGate('photo-correct'), true);
        } else {
          expect(runtime.acceptGate('accepted'), true);
        }
        runtime.reveal();
        expect(runtime.finished, true, reason: type);
        expect(runtime.snapshot()['gate_accepted'], ['g']);
      }
    },
  );
  testWidgets(
    'note gate keeps reader input and call waits until ending the connection',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final phone = modernMap(fixture()['phone']);
      final script = {
        'format_version': 2,
        'flow': {
          'start': 'note',
          'scenes': [
            {
              'id': 'note',
              'type': 'write_note',
              'title': 'Catatan baru',
              'next': 'call',
            },
            {
              'id': 'call',
              'type': 'call',
              'contact': 'juno',
              'transcript': 'Aku sudah sampai.',
              'next': 'end',
            },
            {'id': 'end', 'type': 'ending', 'text': 'Selesai'},
          ],
        },
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModernPhonePlayer(
              seriesId: 1,
              phoneConfig: phone,
              auScript: script,
              isTestRig: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('BYPASS PIN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Simpan catatan'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const ValueKey('action_note')),
        'Teks yang kutulis sendiri.',
      );
      await tester.pump();
      await tester.tap(find.text('Simpan catatan'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Home').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Notes'));
      await tester.pumpAndSettle();
      expect(find.text('Teks yang kutulis sendiri.'), findsOneWidget);
      await tester.tap(find.byTooltip('Home').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      expect(find.text('Panggilan Masuk...'), findsOneWidget);
      await tester.tap(find.text('Angkat'));
      await tester.pumpAndSettle();
      expect(find.text('Aku sudah sampai.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('modern_next_message')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Akhiri panggilan'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      expect(find.text('Selesai'), findsOneWidget);
    },
  );
  testWidgets(
    'continuation uses atomic clone API and opens new episode without publishing source',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = FakeModernApi(fixture());
      await tester.pumpWidget(
        MaterialApp(
          home: ModernStudioScreen(
            seriesId: 1,
            episodeId: 8,
            episodeTitle: 'Malam',
            api: api,
            accountId: 'a',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('5. Terbitkan'));
      await tester.tap(find.text('5. Terbitkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buat kelanjutan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buat draf'));
      await tester.pumpAndSettle();
      expect(api.cloneMode, 'continuation');
      expect(api.publishCalls, 0);
      expect(find.text('Malam - Lanjutan'), findsOneWidget);
      expect(find.byType(ModernStudioScreen), findsOneWidget);
      expect(
        tester
            .widget<ModernStudioScreen>(find.byType(ModernStudioScreen))
            .episodeId,
        99,
      );
      expect(
        modernMap(api.saved?['script'])['flow'],
        modernMap(fixture()['script'])['flow'],
      );
    },
  );
  testWidgets(
    'guided choice types a draft and sends before entering next scene',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final phone = modernMap(fixture()['phone']);
      final script = {
        'format_version': 2,
        'flow': {
          'playback': 'guided',
          'start': 's',
          'scenes': [
            {
              'id': 's',
              'type': 'choice',
              'contact': 'juno',
              'messages': [
                {'sender': 'them', 'text': 'Sudah siap?'},
              ],
              'choices': [
                {'text': 'Ya', 'to': 'call'},
              ],
            },
            {
              'id': 'call',
              'type': 'call',
              'contact': 'juno',
              'transcript': 'Aku menunggu.',
              'next': 'end',
            },
            {'id': 'end', 'type': 'ending', 'text': 'Tamat'},
          ],
        },
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModernPhonePlayer(
              seriesId: 1,
              phoneConfig: phone,
              auScript: script,
              isTestRig: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('BYPASS PIN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(find.text('Sudah siap?'), findsOneWidget);
      await tester.tap(find.text('Ya'));
      await tester.pumpAndSettle();
      expect(find.text('Panggilan Masuk...'), findsNothing);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('modern_send_reply')))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const Key('modern_reply_input')),
        'Siap',
      );
      await tester.pump();
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('modern_send_reply')))
            .onPressed,
        isNotNull,
      );
      await tester.enterText(find.byKey(const Key('modern_reply_input')), '');
      await tester.pump();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byKey(const Key('modern_keyboard_space')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('modern_send_reply')));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(find.text('Panggilan Masuk...'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'shared Go canonical fixture saves losslessly and renders referenced mail and ending',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final raw = modernMap(
        jsonDecode(
          File('../contracts/modern-studio-fixture.json').readAsStringSync(),
        ),
      );
      final api = FakeModernApi(raw);
      expect(ModernDocument(raw).validate(), isEmpty);
      await tester.pumpWidget(
        MaterialApp(
          home: ModernStudioScreen(
            seriesId: 1,
            episodeId: 8,
            episodeTitle: 'Shared fixture',
            api: api,
            accountId: 'a',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan draf'));
      await tester.pumpAndSettle();
      expect(api.saved, raw);
      expect(
        modernMap(modernMap(api.saved?['phone'])['device'])['start_minute'],
        0,
      );
      expect(
        modernMap(
          modernMap(api.saved?['phone'])['device'],
        )['allow_reader_name'],
        false,
      );
      final phone = modernCopy(raw['phone']);
      modernMap(phone['device'])['wallpapers'] = <String>[];
      final script = modernCopy(raw['script']);
      final flow = modernMap(script['flow']);
      flow['start'] = 'mail';
      flow['playback'] = 'manual';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModernPhonePlayer(
              seriesId: 1,
              phoneConfig: phone,
              auScript: script,
              isTestRig: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('BYPASS PIN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Messages'));
      await tester.pumpAndSettle();
      expect(find.text('Before departure'), findsOneWidget);
      expect(find.text('Meet at the station'), findsOneWidget);
      await tester.tap(find.text('Selesai membaca'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('modern_next_message')));
      await tester.pumpAndSettle();
      expect(find.text('At the station'), findsOneWidget);
      expect(find.text('Remember the tickets'), findsOneWidget);
      expect(find.text('You made it'), findsOneWidget);
    },
  );
}
