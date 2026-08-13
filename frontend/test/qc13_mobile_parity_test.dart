import 'package:au_reader/core/l10n/app_strings.dart';
import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/author/ai/ai_studio_models.dart';
import 'package:au_reader/features/author/studio/classic_qc_carousel_sheet.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:au_reader/features/reader/widgets/modern_story_runtime.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _LocaleAuthProvider extends AuthProvider {
  _LocaleAuthProvider(this._code);
  final String _code;
  @override
  String get languageCode => _code;
}

void main() {
  group('QC-13 Mobile Parity', () {
    test(
      'Q13-05 ModernStoryRuntime deduplicates identical owner choice echoes in responses and target scenes',
      () {
        // Case A: duplicate owner echo at head of choice responses
        final runtimeA = ModernStoryRuntime({
          'flow': {
            'start': 'scene_choice',
            'scenes': [
              {
                'id': 'scene_choice',
                'type': 'choice',
                'choices': [
                  {
                    'id': 'c1',
                    'text': 'Aku langsung berangkat sekarang.',
                    'to': 'scene_next',
                    'responses': [
                      {
                        'sender': 'owner_aru',
                        'text': 'Aku langsung berangkat sekarang.',
                      },
                      {'sender': 'c_naya', 'text': 'Oke hati-hati ya!'},
                    ],
                  },
                ],
              },
              {
                'id': 'scene_next',
                'type': 'chat',
                'messages': [
                  {'sender': 'c_naya', 'text': 'Kabari kalau sudah sampai.'},
                ],
              },
            ],
          },
        }, ownerId: 'owner_aru');

        expect(runtimeA.isOwnerSender('me'), isTrue);
        expect(runtimeA.isOwnerSender('owner_aru'), isTrue);
        expect(runtimeA.isOwnerSender('c_naya'), isFalse);

        runtimeA.choose(0);
        runtimeA.reveal();
        final textsA = runtimeA.history.map((m) => '${m['text']}').toList();
        expect(textsA, [
          'Aku langsung berangkat sekarang.',
          'Oke hati-hati ya!',
        ]);

        // Case B: choice with no responses jumping to scene_next whose messages[0] echoes choice
        final runtimeB = ModernStoryRuntime({
          'flow': {
            'start': 'scene_choice',
            'scenes': [
              {
                'id': 'scene_choice',
                'type': 'choice',
                'choices': [
                  {
                    'id': 'c1',
                    'text': 'Aku langsung berangkat sekarang.',
                    'to': 'scene_next',
                  },
                ],
              },
              {
                'id': 'scene_next',
                'type': 'chat',
                'messages': [
                  {
                    'sender': 'owner_aru',
                    'text': 'Aku langsung berangkat sekarang.',
                  },
                  {'sender': 'c_naya', 'text': 'Kabari kalau sudah sampai.'},
                ],
              },
            ],
          },
        }, ownerId: 'owner_aru');

        runtimeB.choose(0);
        runtimeB.reveal(); // advances pendingTarget -> scene_next
        runtimeB.reveal(); // skips duplicate echo and shows Naya's line
        final textsB = runtimeB.history.map((m) => '${m['text']}').toList();
        expect(textsB, [
          'Aku langsung berangkat sekarang.',
          'Kabari kalau sudah sampai.',
        ]);
      },
    );

    test(
      'Q13-10 aiResolveCharacterLabel resolves cast keys, case-insensitive display names, and special roles',
      () {
        final cast = {'c_aru': 'Aru Pratama', 'c_naya': 'Naya'};
        expect(aiResolveCharacterLabel('c_aru', cast), 'Aru Pratama');
        expect(aiResolveCharacterLabel('C_ARU', cast), 'Aru Pratama');
        expect(aiResolveCharacterLabel('Naya', cast), 'Naya');
        expect(aiResolveCharacterLabel('naya', cast), 'Naya');
        expect(aiResolveCharacterLabel('me', cast), 'Pemilik ponsel');
        expect(
          aiResolveCharacterLabel('me', cast, english: true),
          'Phone owner',
        );
        expect(aiResolveCharacterLabel('them', cast), 'Lawan bicara');
        expect(
          aiResolveCharacterLabel(
            'opaque_unknown_99',
            cast,
            fallback: (_) => 'Tokoh tersimpan 1',
          ),
          'Tokoh tersimpan 1',
        );
      },
    );

    test(
      'Q13-04 AppStrings translates English Free quota and Pro messages into Indonesian',
      () {
        final exactBackend = AppStrings.translateServerMessage(
          'Free accounts are limited to 15 scenes per episode. Upgrade to Author Pro to unlock unlimited scenes.',
          'id',
        );
        expect(exactBackend, contains('maksimal 15 adegan'));
        expect(exactBackend, contains('Author Pro'));

        final variantBackend = AppStrings.translateServerMessage(
          'Free Author accounts are limited to 15 scenes per episode. Upgrade to Author Pro for unlimited scenes.',
          'id',
        );
        expect(variantBackend, contains('maksimal 15 adegan'));

        final analyticsMsg = AppStrings.translateServerMessage(
          '30 and 90-day analytics ranges are exclusive to Author Pro accounts.',
          'id',
        );
        expect(analyticsMsg, contains('30 dan 90 hari'));
      },
    );

    testWidgets(
      'Q13-12 ClassicQcCarouselPreviewSheet supports jump-to-edit and insert-after callbacks',
      (tester) async {
        final auth = _LocaleAuthProvider('id');
        addTearDown(auth.dispose);

        int? editedIdx;
        int? insertedAfterIdx;
        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              home: Scaffold(
                body: ClassicQcCarouselPreviewSheet(
                  title: 'Episode Uji',
                  aspectRatio: '4:5',
                  panels: [
                    {
                      'mode': 'narration',
                      'skin': 'book',
                      'theme': 'dark',
                      'doc_json': {'paragraphs': 'Slide pertama.'},
                    },
                    {
                      'mode': 'narration',
                      'skin': 'book',
                      'theme': 'dark',
                      'doc_json': {'paragraphs': 'Slide kedua.'},
                    },
                  ],
                  cast: const <ClassicCastMember>[],
                  onEditSlide: (i) => editedIdx = i,
                  onInsertAfter: (i) => insertedAfterIdx = i,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Pratinjau Pembaca (Coba Baca)'), findsOneWidget);
        expect(find.text('Edit slide ini'), findsOneWidget);
        expect(find.text('Sisip slide setelah ini'), findsOneWidget);

        await tester.tap(find.text('Edit slide ini'));
        await tester.pumpAndSettle();
        expect(editedIdx, 0);

        await tester.tap(find.text('Sisip slide setelah ini'));
        await tester.pumpAndSettle();
        expect(insertedAfterIdx, 0);
      },
    );
  });
}
