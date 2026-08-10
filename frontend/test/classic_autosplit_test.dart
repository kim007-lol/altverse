import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/features/author/studio/classic_autosplit.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';

void main() {
  const sampleCast = [
    ClassicCastMember(
      charKey: 'c_kalu',
      displayName: 'Kalu',
      fullName: 'Kaluna Anwesha',
      handle: 'kanwesha',
      gender: 'female',
      defaultTheme: 'light',
      isProtagonist: true,
      contactAliases: {'c_aru': 'Bu Kaluna A.'},
    ),
    ClassicCastMember(
      charKey: 'c_aru',
      displayName: 'Aru',
      fullName: 'Arunika Pratama',
      handle: 'arunika',
      gender: 'male',
      defaultTheme: 'dark',
      isProtagonist: false,
      contactAliases: {'c_kalu': 'Aru Kampus'},
    ),
  ];

  test('resolveContactAliasesForViewer maps aliases for active POV', () {
    expect(
      ClassicAutoSplit.resolveContactAliasesForViewer(sampleCast, 'c_kalu'),
      {'c_aru': 'Aru Kampus'},
    );
    expect(
      ClassicAutoSplit.resolveContactAliasesForViewer(sampleCast, 'c_aru'),
      {'c_kalu': 'Bu Kaluna A.'},
    );
  });

  test('autoSplitChatMessages handles repeat_last, divider, and none', () {
    final msgs = List.generate(
      14,
      (idx) => <String, dynamic>{
        'id': 'm_${idx + 1}',
        'kind': 'text',
        'senderId': idx.isEven ? 'c_aru' : 'c_kalu',
        'sender': idx.isEven ? 'Aru' : 'Kalu',
        'text':
            'Pesan ke-${idx + 1} yang cukup panjang supaya terpecah otomatis ke beberapa slide.',
        'time': '21:15',
        'isMe': idx.isOdd,
      },
    );

    final repeatChunks = ClassicAutoSplit.autoSplitChatMessages(
      msgs,
      aspectRatio: '4:5',
      carryOverMode: 'repeat_last',
    );
    expect(repeatChunks.length, greaterThanOrEqualTo(2));
    final lastText = repeatChunks[0].last['text'];
    expect(repeatChunks[1].any((m) => m['text'] == lastText), isTrue);

    final dividerChunks = ClassicAutoSplit.autoSplitChatMessages(
      msgs,
      aspectRatio: '4:5',
      carryOverMode: 'divider',
    );
    expect(dividerChunks.length, greaterThanOrEqualTo(2));
    expect(dividerChunks[1].first['kind'], 'separator');
    expect(dividerChunks[1].first['text'], 'Lanjutan percakapan');

    final noneChunks = ClassicAutoSplit.autoSplitChatMessages(
      msgs,
      aspectRatio: '4:5',
      carryOverMode: 'none',
    );
    final totalNone = noneChunks.fold<int>(0, (s, c) => s + c.length);
    expect(totalNone, msgs.length);
  });

  test('autoSplitNarrationText preserves cursor across pages', () {
    final p1 = List.filled(7, 'Malam itu hujan turun sejak sore. ').join();
    final p2 = List.filled(7, 'Jam di laptop menunjukkan 22.41 malam. ').join();
    final full = '${p1.trim()}\n\n${p2.trim()}';
    final cursor = full.indexOf('22.41') + 2;

    final res = ClassicAutoSplit.autoSplitNarrationText(
      full,
      maxCharsPerSlide: 280,
      cursorOffset: cursor,
    );
    expect(res.pages.length, greaterThanOrEqualTo(2));
    expect(res.cursorPageIndex, greaterThanOrEqualTo(1));
    expect(
      res.cursorOffsetInPage,
      inInclusiveRange(0, res.pages[res.cursorPageIndex].length),
    );
  });

  test('parseQuickScriptToPanels builds narration + chat with POV & aliases', () {
    const script = '''
[narasi]
Malam itu lampu lorong fakultas sudah redup.

[chat]
Aru: kamu masih di kampus?
Kalu: masih, lagi ngoreksi UTS
Aru: tunggu di lobi ya
''';
    final panels = ClassicAutoSplit.parseQuickScriptToPanels(
      script,
      cast: sampleCast,
      aspectRatio: '4:5',
      chatSkin: 'whatsapp',
    );
    expect(panels.length, 2);
    expect(panels[0]['mode'], 'narration');
    expect(panels[1]['mode'], 'chat');
    final doc = panels[1]['doc_json'] as Map<String, dynamic>;
    expect((doc['participantNameOverrides'] as Map)['c_aru'], 'Aru Kampus');
    final msgs = doc['messages'] as List;
    expect(msgs.length, 3);
    expect((msgs[0] as Map)['isMe'], isFalse);
    expect((msgs[1] as Map)['isMe'], isTrue);
  });

  test('chunkSlidesForX and PDF builder work cleanly', () {
    expect(
      ClassicAutoSplit.chunkSlidesForX([1, 2, 3, 4, 5, 6, 7, 8, 9]),
      [
        [1, 2, 3, 4],
        [5, 6, 7, 8],
        [9],
      ],
    );
    final pdf = ClassicAutoSplit.buildPdfBytesFromJpegs([
      PdfJpegPage(
        bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
        width: 1080,
        height: 1350,
      ),
    ]);
    final text = latin1.decode(pdf);
    expect(text.startsWith('%PDF-1.4'), isTrue);
    expect(text.contains('/Subtype /Image'), isTrue);
    expect(text.trimRight().endsWith('%%EOF'), isTrue);
    expect(ClassicAutoSplit.bubbleColorPresets.length, 18);
    expect(ClassicAutoSplit.quickSlideCards.length, 12);
    expect(ClassicAutoSplit.isLightHex('#D9FDD3'), isTrue);
    expect(ClassicAutoSplit.isLightHex('#18181B'), isFalse);
  });
}
