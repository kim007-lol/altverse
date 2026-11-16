import 'package:au_reader/features/author/studio/classic_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleCast = [
    ClassicCastMember(
      charKey: 'c1',
      displayName: 'Jeno',
      handle: 'jnlee',
    ),
  ];

  group('Fase 4 Image, Cover, Collage, Crop & Photo Effects', () {
    test('normalizes image skins, photo effects, and clamps interactive crop bounds', () {
      expect(ClassicStudioLogic.normalizeImageSkin('cover_title'), 'cover_title');
      expect(ClassicStudioLogic.normalizeImageSkin('photo_collage'), 'photo_collage');
      expect(ClassicStudioLogic.normalizeImageSkin('ktp'), 'upload_image');

      expect(ClassicStudioLogic.normalizePhotoEffect('flashback_sepia'), 'flashback_sepia');
      expect(ClassicStudioLogic.normalizePhotoEffect('film_grain'), 'film_grain');
      expect(ClassicStudioLogic.normalizePhotoEffect('cold_blue'), 'cold_blue');
      expect(ClassicStudioLogic.normalizePhotoEffect('unknown_fx'), 'none');

      final crop = ClassicStudioLogic.clampCropTransform({'x': 4.0, 'y': -2.0, 'zoom': 8.0});
      expect(crop['x'], 0.5);
      expect(crop['y'], -0.5);
      expect(crop['zoom'], 3.0);
    });

    test('builds starter cover, collage, and upload_image panels with safe URLs', () {
      final cover = ClassicStudioLogic.createStarterCoverPanel(
        partLabel: 'PART 08',
        title: 'Terlambat Pulang',
      );
      expect(cover['mode'], 'image');
      expect(cover['skin'], 'cover_title');

      final img = ClassicStudioLogic.createStarterImagePanel('episodes/sample.jpg');
      expect(img['source_kind'], 'upload');
      expect(img['skin'], 'upload_image');

      final parsed = ClassicStudioLogic.extractImageSlideDoc({
        'collageLayout': '4_grid',
        'photos': [
          'https://cdn.example/1.jpg',
          'javascript:alert(1)',
          'https://cdn.example/2.jpg',
          'https://cdn.example/3.jpg',
          'https://cdn.example/4.jpg',
          'https://cdn.example/5.jpg',
        ],
      });
      expect((parsed['photos'] as List).length, 4);
    });

    testWidgets('ClassicSlideCanvas renders cover_title, photo_collage, and upload_image cleanly',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'image',
                skin: 'cover_title',
                cast: sampleCast,
                docJson: {
                  'partLabel': 'PART 09',
                  'title': 'Stasiun Terakhir',
                  'subtitle': 'Malam itu semuanya berubah.',
                  'effect': 'flashback_sepia',
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('PART 09'), findsOneWidget);
      expect(find.text('Stasiun Terakhir'), findsOneWidget);
      expect(find.text('Altverse · Cerita Fiksi'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'image',
                skin: 'photo_collage',
                cast: sampleCast,
                docJson: {
                  'collageLayout': '3_grid',
                  'caption': 'Tiga sudut kenangan.',
                  'photos': <String>[],
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('Tiga sudut kenangan.'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'image',
                skin: 'upload_image',
                cast: sampleCast,
                docJson: {
                  'caption': 'Lampiran foto adegan',
                  'effect': 'cold_blue',
                  'crop': {'x': 0.1, 'y': -0.1, 'zoom': 1.5},
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('Lampiran foto adegan'), findsOneWidget);
    });
  });
}

