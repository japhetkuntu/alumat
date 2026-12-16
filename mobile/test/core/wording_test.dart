import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // The app serves churches, clubs and professional bodies as well as schools. Words that assume
  // a school belong to the community's own settings (see CommunitySettings), never in the text.
  test('nothing the app says assumes the community is an alumni association', () {
    final assumes = RegExp('alumni|alumnus|alumna|classmate|old student', caseSensitive: false);
    // A quoted string with a space in it is something a person reads; routes, keys and imports are not.
    final text = RegExp(r'''(['"])((?:(?!\1).)*\s(?:(?!\1).)*)\1''');
    final found = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.endsWith('.g.dart')) continue;
      if (file.path.endsWith('.freezed.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trimLeft();
        if (line.startsWith('//') || line.startsWith('import ')) continue;
        for (final m in text.allMatches(line)) {
          if (assumes.hasMatch(m.group(2)!)) found.add('${file.path}:${i + 1}  ${m.group(2)}');
        }
      }
    }
    expect(found, isEmpty, reason: found.join('\n'));
  });
}
