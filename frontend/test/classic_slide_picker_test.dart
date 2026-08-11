import 'package:au_reader/core/services/auth_provider.dart';
import 'package:au_reader/features/author/studio/classic_autosplit.dart';
import 'package:au_reader/features/author/studio/classic_fase6_logic.dart';
import 'package:au_reader/features/author/studio/classic_slide_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _TestLocaleAuthProvider extends AuthProvider {
  _TestLocaleAuthProvider(this._code);
  final String _code;

  @override
  String get languageCode => _code;
}

void main() {
  group('ClassicSlidePickerCatalog unit tests', () {
    test('defines all 8 required app categories in order', () {
      expect(
        ClassicSlidePickerCatalog.categories.map((c) => c.id).toList(),
        [
          'quick',
          'whatsapp',
          'instagram',
          'x',
          'bumble',
          'other_chat',
          'call_work',
          'narration_other',
        ],
      );
      expect(ClassicSlidePickerCatalog.categories.first.labelId, 'Mulai Cepat');
      expect(ClassicSlidePickerCatalog.categories.first.labelEn, 'Quick Start');
    });

    test('covers every QuickSlideCard and every Fase 6 skin without hidden drawers', () {
      final catalogKeys = {
        for (final item in ClassicSlidePickerCatalog.items)
          '${item.mode}:${item.skin}',
      };

      for (final card in ClassicAutoSplit.quickSlideCards) {
        expect(
          catalogKeys.contains('${card.mode}:${card.skin}'),
          isTrue,
          reason: 'Missing quickSlideCard ${card.mode}:${card.skin}',
        );
      }

      for (final f6 in ClassicFase6Logic.skins) {
        expect(
          catalogKeys.contains('${f6.mode}:${f6.id}'),
          isTrue,
          reason: 'Missing Fase 6 skin ${f6.mode}:${f6.id}',
        );
      }

      for (final expectedChatSkin in const [
        'whatsapp',
        'imessage_glass',
        'imessage',
        'ig_dm',
        'line',
        'telegram',
        'messenger',
        'tiktok_dm',
        'discord',
        'kakao',
      ]) {
        expect(
          catalogKeys.contains('chat:$expectedChatSkin'),
          isTrue,
          reason: 'Missing chat skin $expectedChatSkin',
        );
      }
    });

    test('supports instant bilingual ID and EN search and deduplicates results', () {
      final waResults = ClassicSlidePickerCatalog.filterGrouped(query: 'whatsapp');
      expect(waResults.keys, contains('whatsapp'));
      expect(waResults.keys, isNot(contains('quick')));

      final idSearch = ClassicSlidePickerCatalog.filterGrouped(query: 'layar kunci');
      expect(idSearch['narration_other']?.any((i) => i.skin == 'ios_lockscreen'), isTrue);

      final enSearch = ClassicSlidePickerCatalog.filterGrouped(query: 'lock screen');
      expect(enSearch['narration_other']?.any((i) => i.skin == 'ios_lockscreen'), isTrue);

      final emailSearch = ClassicSlidePickerCatalog.filterGrouped(query: 'email');
      expect(emailSearch['call_work']?.any((i) => i.skin == 'gmail_thread'), isTrue);

      final empty = ClassicSlidePickerCatalog.filterGrouped(query: 'zzz_not_found_123');
      expect(empty, isEmpty);
    });
  });

  group('ClassicSlidePickerView widget tests', () {
    Future<void> mountPicker(
      WidgetTester tester, {
      String locale = 'id',
      ValueChanged<ClassicQuickSlideCard>? onSelectCard,
      void Function(String mode, String skin)? onSelectAnySkin,
      VoidCallback? onSelectMultiImages,
      VoidCallback? onOpenQuickScript,
    }) async {
      final auth = _TestLocaleAuthProvider(locale);
      addTearDown(auth.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: Scaffold(
              backgroundColor: const Color(0xFF141720),
              body: ClassicSlidePickerView(
                onSelectCard: onSelectCard ?? (_) {},
                onSelectAnySkin: onSelectAnySkin ?? (_, _) {},
                onSelectMultiImages: onSelectMultiImages ?? () {},
                onOpenQuickScript: onOpenQuickScript ?? () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('filters by bilingual query, shows empty state, and resets cleanly', (tester) async {
      await mountPicker(tester, locale: 'id');

      // Quick Start and category chips are rendered
      expect(find.byKey(const Key('picker_cat_all')), findsOneWidget);
      expect(find.byKey(const Key('picker_cat_whatsapp')), findsOneWidget);
      expect(find.byKey(const Key('picker_cat_instagram')), findsOneWidget);

      // Search by English term while UI is Indonesian
      await tester.enterText(
        find.byKey(const Key('classic_slide_picker_search')),
        'gmail',
      );
      await tester.pumpAndSettle();
      expect(find.text('Email Thread (Gmail)'), findsOneWidget);

      // Trigger empty state
      await tester.enterText(
        find.byKey(const Key('classic_slide_picker_search')),
        'tidakada_skin_xyz',
      );
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada tipe slide yang cocok'), findsOneWidget);
      expect(find.byKey(const Key('classic_slide_picker_reset')), findsOneWidget);

      // Tap Reset pencarian
      await tester.tap(find.byKey(const Key('classic_slide_picker_reset')));
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada tipe slide yang cocok'), findsNothing);
      expect(find.byKey(const Key('picker_item_quick_narasi')), findsOneWidget);
    });

    testWidgets('category chip filters items and triggers callbacks cleanly', (tester) async {
      var openedQuickScript = false;
      var openedMultiImage = false;
      String? pickedMode;
      String? pickedSkin;

      await mountPicker(
        tester,
        locale: 'en',
        onOpenQuickScript: () => openedQuickScript = true,
        onSelectMultiImages: () => openedMultiImage = true,
        onSelectAnySkin: (m, s) {
          pickedMode = m;
          pickedSkin = s;
        },
      );

      // Quick Script CTA works
      await tester.tap(find.text('Open Quick Script'));
      await tester.pumpAndSettle();
      expect(openedQuickScript, isTrue);

      // Multi-image upload CTA works
      final multiBtn = find.byKey(
        const Key('picker_item_quick_gambar_sendiri'),
      );
      await tester.ensureVisible(multiBtn);
      await tester.pumpAndSettle();
      await tester.tap(multiBtn);
      await tester.pumpAndSettle();
      expect(openedMultiImage, isTrue);

      // Filter to Call, Email & Work category chip and select Gmail
      await tester.drag(find.byType(ListView).first, const Offset(0, 500));
      await tester.pumpAndSettle();
      final chipScroll = find
          .ancestor(
            of: find.byKey(const Key('picker_cat_all')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('picker_cat_call_work')),
        200,
        scrollable: chipScroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('picker_cat_call_work')));
      await tester.pumpAndSettle();
      final gmailItem = find.byKey(const Key('picker_item_gmail_thread'));
      await tester.ensureVisible(gmailItem);
      await tester.pumpAndSettle();
      await tester.tap(gmailItem);
      await tester.pumpAndSettle();
      expect(pickedMode, 'corpo');
      expect(pickedSkin, 'gmail_thread');
    });
  });
}
