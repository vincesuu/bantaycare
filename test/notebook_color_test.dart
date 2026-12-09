import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/shared/widgets/care_notebook.dart';
import 'package:bantaycare/shared/widgets/care_notebook_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final first = a.computeLuminance(), second = b.computeLuminance();
  return first >= second
      ? (first + .05) / (second + .05)
      : (second + .05) / (first + .05);
}

void main() {
  test('notebook text and semantic states meet normal-text contrast', () {
    final textPairs = <String, (Color, Color)>{
      'primary action': (Colors.white, CareNotebookColors.forest),
      'awaiting acknowledgment': (
        CareNotebookColors.warning,
        CareNotebookColors.amber,
      ),
      'note': (CareNotebookColors.ink, CareNotebookColors.sage),
      'task snapshot': (CareNotebookColors.ink, CareNotebookColors.tasks),
      'body': (CareNotebookColors.ink, CareNotebookColors.ivory),
      'metadata': (CareNotebookColors.muted, CareNotebookColors.paper),
      'field hint/helper': (
        CareNotebookColors.helper,
        CareNotebookColors.field,
      ),
      'wash top': (CareNotebookColors.ink, CareNotebookColors.washTop),
      'wash middle': (CareNotebookColors.ink, CareNotebookColors.washMiddle),
      'wash bottom': (CareNotebookColors.ink, CareNotebookColors.washBottom),
      'canceled and error': (CareNotebookColors.error, CareNotebookColors.rose),
      'acknowledged': (CareNotebookColors.forest, CareNotebookColors.sage),
    };
    for (final entry in textPairs.entries) {
      expect(
        _contrast(entry.value.$1, entry.value.$2),
        greaterThanOrEqualTo(4.5),
        reason: entry.key,
      );
    }
    expect(
      _contrast(CareNotebookColors.emerald, CareNotebookColors.sage),
      greaterThanOrEqualTo(3),
      reason:
          'Emerald is used for state icons and outlines, with forest labels.',
    );
  });
  testWidgets(
    'notebook colors remain local and disabled actions stay disabled',
    (tester) async {
      Color? inside, outside;
      final base = AppTheme.light();
      await tester.pumpWidget(
        MaterialApp(
          theme: base,
          home: Scaffold(
            body: Column(
              children: [
                CareNotebookSurface(
                  child: Builder(
                    builder: (context) {
                      inside = Theme.of(context).colorScheme.primary;
                      return const FilledButton(
                        onPressed: null,
                        child: Text('View handover'),
                      );
                    },
                  ),
                ),
                Builder(
                  builder: (context) {
                    outside = Theme.of(context).colorScheme.primary;
                    return const SizedBox();
                  },
                ),
              ],
            ),
          ),
        ),
      );
      expect(inside, CareNotebookColors.forest);
      expect(outside, base.colorScheme.primary);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
