import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Rules about the code itself, so a later change cannot quietly break them.
void main() {
  final sources = {
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .where((f) => !f.path.endsWith('.g.dart'))
            .where((f) => !f.path.contains('l10n')))
      file.path: file.readAsStringSync(),
  };

  Iterable<String> filesWith(Pattern pattern) =>
      sources.entries.where((e) => e.value.contains(pattern)).map((e) => e.key);

  test('P3 every text field is the one that stops keyboard learning', () {
    expect(filesWith(RegExp(r'\b(TextField|TextFormField|SearchBar)\(')), [
      'lib/ui/widgets/entry_field.dart',
    ]);
    expect(
      sources['lib/ui/widgets/entry_field.dart'],
      contains('enableIMEPersonalizedLearning: false'),
    );
  });

  test('P4 nothing is written to the phone log', () {
    expect(filesWith(RegExp(r'\b(print|debugPrint|log)\(')), isEmpty);
  });

  test('E12 no words are written straight into a screen', () {
    expect(filesWith(RegExp(r'''\bText\(\s*['"][^'"$]*[A-Za-z]''')), isEmpty);
  });

  test('colours are only named in the theme', () {
    expect(filesWith(RegExp(r'\bColor\(0x')), ['lib/ui/theme.dart']);
  });

  test('P2 the database folder matches the Android transfer rules', () {
    final folder = RegExp("databaseFolder = '(.+)'")
        .firstMatch(sources['lib/data/database.dart']!)![1];
    for (final file in ['data_extraction_rules', 'backup_rules']) {
      final rules = File('android/app/src/main/res/xml/$file.xml')
          .readAsStringSync();
      expect(rules, contains('domain="file" path="$folder/"'));
    }
  });
}
