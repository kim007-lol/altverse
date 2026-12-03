import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/author/widgets/series_genre_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('author can select multiple genres and deselect one', (
    tester,
  ) async {
    var selectedIds = <int>{1};

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            body: Center(
              child: SeriesGenreSelector(
                genres: const [
                  SeriesGenreOption(id: 1, name: 'Action'),
                  SeriesGenreOption(id: 2, name: 'Romance'),
                ],
                selectedIds: selectedIds,
                onChanged: (ids) => setState(() => selectedIds = ids),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Romance'));
    await tester.pumpAndSettle();
    expect(selectedIds, {1, 2});

    await tester.tap(find.text('Action'));
    await tester.pumpAndSettle();
    expect(selectedIds, {2});
  });
}
