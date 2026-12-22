import 'package:rekeens_flutter_cli/utils/simple_line_diff.dart';
import 'package:test/test.dart';

void main() {
  group('createUnifiedLineDiff', () {
    test('returns an empty string for identical content', () {
      final diff = createUnifiedLineDiff(
        oldContent: 'one\ntwo\n',
        newContent: 'one\ntwo\n',
        oldLabel: 'a/file.txt',
        newLabel: 'b/file.txt',
      );

      expect(diff, isEmpty);
    });

    test('renders a readable unified-like modification diff', () {
      final diff = createUnifiedLineDiff(
        oldContent: 'one\ntwo\nthree\n',
        newContent: 'one\nTWO\nthree\n',
        oldLabel: 'a/file.txt',
        newLabel: 'b/file.txt',
      );

      expect(diff, contains('--- a/file.txt'));
      expect(diff, contains('+++ b/file.txt'));
      expect(diff, contains('@@ -1,3 +1,3 @@'));
      expect(diff, contains(' one\n-two\n+TWO\n three'));
    });

    test('represents a missing final newline explicitly', () {
      final diff = createUnifiedLineDiff(
        oldContent: 'one\ntwo',
        newContent: 'one\ntwo\n',
        oldLabel: 'a/file.txt',
        newLabel: 'b/file.txt',
      );

      expect(diff, contains('-two'));
      expect(diff, contains('\\ No newline at end of file'));
      expect(diff, contains('+two'));
    });

    test('renders insertions and deletions', () {
      final diff = createUnifiedLineDiff(
        oldContent: 'one\nthree\n',
        newContent: 'one\ntwo\nthree\n',
        oldLabel: 'a/file.txt',
        newLabel: 'b/file.txt',
      );

      expect(diff, contains('+two'));
      expect(diff, contains(' one'));
      expect(diff, contains(' three'));
    });

    test('separates distant changes into concise hunks', () {
      final oldLines = List.generate(20, (index) => 'line ${index + 1}');
      final newLines = List.of(oldLines)
        ..[1] = 'changed 2'
        ..[18] = 'changed 19';

      final diff = createUnifiedLineDiff(
        oldContent: '${oldLines.join('\n')}\n',
        newContent: '${newLines.join('\n')}\n',
        oldLabel: 'a/file.txt',
        newLabel: 'b/file.txt',
      );

      expect('@@'.allMatches(diff).length, greaterThan(1));
      expect(diff, contains('-line 2'));
      expect(diff, contains('+changed 2'));
      expect(diff, contains('-line 19'));
      expect(diff, contains('+changed 19'));
      expect(diff, isNot(contains(' line 10\n')));
    });
  });
}
