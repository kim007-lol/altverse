import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/features/author/studio/classic_fase5_reader_logic.dart';
import 'package:au_reader/features/author/studio/classic_qc_carousel_sheet.dart';

void main() {
  group('Fase 5 Unified Carousel, Deep-Link, Telemetry & Masterlist Logic', () {
    test('resolves panelUid deep-link and clamps carousel bounds', () {
      final pages = [
        {'id': 1, 'page_number': 1, 'panel_uid': 'pan-1', 'image_path': '/api/images/1.webp'},
        {'id': 2, 'page_number': 2, 'panel_uid': 'pan-2', 'image_path': '/api/images/2.webp'},
        {'id': 3, 'page_number': 3, 'panel_uid': 'pan-3', 'image_path': '/api/images/3.webp'},
      ];

      expect(resolveClassicCarouselStartIndex(pages, panelUid: 'pan-2'), 1);
      expect(resolveClassicCarouselStartIndex(pages, panelUid: 'unknown', savedPageIndex: 5), 2);
      expect(resolveClassicCarouselStartIndex(pages, savedPageIndex: -2), 0);
    });

    test('panel deep-link is a valid resume position without stored progress', () {
      expect(
        shouldRestoreClassicPosition(hasSavedState: false, hasPanelTarget: true),
        isTrue,
      );
      expect(
        shouldRestoreClassicPosition(hasSavedState: false, hasPanelTarget: false),
        isFalse,
      );
      expect(
        shouldRestoreClassicPosition(hasSavedState: true, hasPanelTarget: false),
        isTrue,
      );
    });

    test('validates qualified carousel read rule and sanitizes panel comments', () {
      expect(isQualifiedCarouselRead(dwellMs: 4900, slidesViewed: 3, reachedEnd: false), isFalse);
      expect(isQualifiedCarouselRead(dwellMs: 5500, slidesViewed: 2, reachedEnd: false), isFalse);
      expect(isQualifiedCarouselRead(dwellMs: 5000, slidesViewed: 3, reachedEnd: false), isTrue);
      expect(isQualifiedCarouselRead(dwellMs: 800, slidesViewed: 1, reachedEnd: true), isTrue);

      expect(sanitizePanelCommentInput('<script>xss()</script> Keren <b>banget</b>!'), 'Keren banget!');
      expect(sanitizePanelCommentInput('   \u0000\u0007   '), '');
    });

    test('parses Masterlist response parts and cast without leaking empty fields', () {
      final parsed = parseClassicMasterlist({
        'series_id': 1,
        'title': 'Senja Kampus',
        'parts': [
          {'episode_id': 101, 'episode_number': 1, 'title': 'Part 1', 'slide_count': 8, 'first_panel_uid': 'pan-1', 'coin_price': 0, 'unlocked': true},
          {'episode_id': 102, 'episode_number': 2, 'title': 'Part 2', 'slide_count': 6, 'first_panel_uid': 'pan-2', 'coin_price': 15, 'unlocked': false},
        ],
        'cast': [
          {'id': 5, 'name': 'Haikal', 'handle': '@haikal_k', 'avatar_path': '/api/images/cast.webp'},
        ],
      });

      expect(parsed.parts.length, 2);
      expect(parsed.parts.first.firstPanelUid, 'pan-1');
      expect(parsed.parts.first.unlocked, isTrue);
      expect(parsed.parts[1].coinPrice, 15);
      expect(parsed.parts[1].unlocked, isFalse);
      expect(parsed.cast.length, 1);
      expect(parsed.cast.first.name, 'Haikal');
    });
  });

  testWidgets('Fase 5 QC Reread Carousel Preview renders slides cleanly', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 390,
            height: 700,
            child: ClassicQcCarouselPreviewSheet(
              title: 'QC Episode 1',
              aspectRatio: '4:5',
              panels: [
                {'panel_uid': 'pan-1', 'mode': 'chat', 'skin': 'wa_ios', 'doc_json': {}},
                {'panel_uid': 'pan-2', 'mode': 'editorial', 'skin': 'notes_white', 'doc_json': {}},
              ],
              cast: [],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('1 / 2'), findsOneWidget);
  });
}

