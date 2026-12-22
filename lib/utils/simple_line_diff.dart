const _missingFinalNewlineMarker = '\u0000missing-final-newline';

String createUnifiedLineDiff({
  required String oldContent,
  required String newContent,
  required String oldLabel,
  required String newLabel,
  int contextLines = 3,
}) {
  final oldEndsWithNewline = oldContent.endsWith('\n');
  final newEndsWithNewline = newContent.endsWith('\n');
  final newlineEndingDiffers = oldEndsWithNewline != newEndsWithNewline;
  final oldLines = _splitLines(oldContent);
  final newLines = _splitLines(newContent);
  if (newlineEndingDiffers && !oldEndsWithNewline && oldLines.isNotEmpty) {
    oldLines[oldLines.length - 1] += _missingFinalNewlineMarker;
  }
  if (newlineEndingDiffers && !newEndsWithNewline && newLines.isNotEmpty) {
    newLines[newLines.length - 1] += _missingFinalNewlineMarker;
  }

  final operations = _buildOperations(oldLines, newLines);
  final changeIndexes = <int>[
    for (var i = 0; i < operations.length; i++)
      if (operations[i].type != _DiffOperationType.equal) i,
  ];
  if (changeIndexes.isEmpty) return '';

  final buffer = StringBuffer()
    ..writeln('--- $oldLabel')
    ..writeln('+++ $newLabel');

  var rangeStart = changeIndexes.first;
  var rangeEnd = rangeStart;
  final ranges = <List<int>>[];
  for (final index in changeIndexes.skip(1)) {
    if (index - rangeEnd <= contextLines * 2 + 1) {
      rangeEnd = index;
    } else {
      ranges.add([rangeStart, rangeEnd]);
      rangeStart = index;
      rangeEnd = index;
    }
  }
  ranges.add([rangeStart, rangeEnd]);

  for (final range in ranges) {
    final hunkStart = range[0] - contextLines < 0 ? 0 : range[0] - contextLines;
    final hunkEnd = range[1] + contextLines + 1 > operations.length
        ? operations.length
        : range[1] + contextLines + 1;
    final hunk = operations.sublist(hunkStart, hunkEnd);

    var oldCount = 0;
    var newCount = 0;
    for (final operation in hunk) {
      if (operation.type != _DiffOperationType.insertion) oldCount++;
      if (operation.type != _DiffOperationType.deletion) newCount++;
    }

    final oldStart = _hunkStartLine(
      operations,
      hunkStart,
      hunkEnd,
      oldFile: true,
    );
    final newStart = _hunkStartLine(
      operations,
      hunkStart,
      hunkEnd,
      oldFile: false,
    );
    buffer.writeln('@@ -$oldStart,$oldCount +$newStart,$newCount @@');

    for (final operation in hunk) {
      var text = operation.text;
      final missingFinalNewline = text.endsWith(_missingFinalNewlineMarker);
      if (missingFinalNewline) {
        text = text.substring(
          0,
          text.length - _missingFinalNewlineMarker.length,
        );
      }
      switch (operation.type) {
        case _DiffOperationType.equal:
          buffer.writeln(' $text');
        case _DiffOperationType.deletion:
          buffer.writeln('-$text');
        case _DiffOperationType.insertion:
          buffer.writeln('+$text');
      }
      if (missingFinalNewline) {
        buffer.writeln('\\ No newline at end of file');
      }
    }
  }

  return buffer.toString();
}

List<String> _splitLines(String content) {
  if (content.isEmpty) return const [];
  final lines = content.split('\n');
  if (lines.isNotEmpty && lines.last.isEmpty) {
    lines.removeLast();
  }
  return lines;
}

List<_DiffOperation> _buildOperations(
  List<String> oldLines,
  List<String> newLines,
) {
  final rowCount = oldLines.length + 1;
  final columnCount = newLines.length + 1;
  final lengths = List.generate(
    rowCount,
    (_) => List<int>.filled(columnCount, 0),
  );

  for (var oldIndex = oldLines.length - 1; oldIndex >= 0; oldIndex--) {
    for (var newIndex = newLines.length - 1; newIndex >= 0; newIndex--) {
      if (oldLines[oldIndex] == newLines[newIndex]) {
        lengths[oldIndex][newIndex] = lengths[oldIndex + 1][newIndex + 1] + 1;
      } else {
        final deletionScore = lengths[oldIndex + 1][newIndex];
        final insertionScore = lengths[oldIndex][newIndex + 1];
        lengths[oldIndex][newIndex] = deletionScore >= insertionScore
            ? deletionScore
            : insertionScore;
      }
    }
  }

  final operations = <_DiffOperation>[];
  var oldIndex = 0;
  var newIndex = 0;
  var oldLine = 1;
  var newLine = 1;

  while (oldIndex < oldLines.length && newIndex < newLines.length) {
    if (oldLines[oldIndex] == newLines[newIndex]) {
      operations.add(
        _DiffOperation(
          type: _DiffOperationType.equal,
          text: oldLines[oldIndex],
          oldLine: oldLine,
          newLine: newLine,
        ),
      );
      oldIndex++;
      newIndex++;
      oldLine++;
      newLine++;
    } else if (lengths[oldIndex + 1][newIndex] >=
        lengths[oldIndex][newIndex + 1]) {
      operations.add(
        _DiffOperation(
          type: _DiffOperationType.deletion,
          text: oldLines[oldIndex],
          oldLine: oldLine,
        ),
      );
      oldIndex++;
      oldLine++;
    } else {
      operations.add(
        _DiffOperation(
          type: _DiffOperationType.insertion,
          text: newLines[newIndex],
          newLine: newLine,
        ),
      );
      newIndex++;
      newLine++;
    }
  }

  while (oldIndex < oldLines.length) {
    operations.add(
      _DiffOperation(
        type: _DiffOperationType.deletion,
        text: oldLines[oldIndex],
        oldLine: oldLine,
      ),
    );
    oldIndex++;
    oldLine++;
  }

  while (newIndex < newLines.length) {
    operations.add(
      _DiffOperation(
        type: _DiffOperationType.insertion,
        text: newLines[newIndex],
        newLine: newLine,
      ),
    );
    newIndex++;
    newLine++;
  }

  return operations;
}

int _hunkStartLine(
  List<_DiffOperation> operations,
  int hunkStart,
  int hunkEnd, {
  required bool oldFile,
}) {
  for (var i = hunkStart; i < hunkEnd; i++) {
    final line = oldFile ? operations[i].oldLine : operations[i].newLine;
    if (line != null) return line;
  }
  for (var i = hunkStart - 1; i >= 0; i--) {
    final line = oldFile ? operations[i].oldLine : operations[i].newLine;
    if (line != null) return line;
  }
  return 0;
}

enum _DiffOperationType { equal, deletion, insertion }

class _DiffOperation {
  const _DiffOperation({
    required this.type,
    required this.text,
    this.oldLine,
    this.newLine,
  });

  final _DiffOperationType type;
  final String text;
  final int? oldLine;
  final int? newLine;
}
