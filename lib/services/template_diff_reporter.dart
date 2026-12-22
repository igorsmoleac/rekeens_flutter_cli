import 'package:mason_logger/mason_logger.dart';
import 'package:rekeens_flutter_cli/services/template_diff_service.dart';
import 'package:rekeens_flutter_cli/utils/logger.dart';

class TemplateDiffReporter {
  TemplateDiffReporter({Logger? log}) : _log = log ?? logger;

  final Logger _log;

  void reportDiff(TemplateDiffResult result) {
    _log.info('Template comparison for ${result.projectPath}');
    reportSummary(result);

    if (result.modified.isNotEmpty) {
      _log.info('');
      _log.info('Diffs:');
      for (final file in result.modified) {
        _log.info('');
        _log.info(file.relativePath);
        if (file.diff != null) {
          _log.info(file.diff!.trimRight());
        }
      }
    }

    if (!result.hasChanges) {
      _log.success('Project templates are up to date.');
    }
  }

  void reportUpgradePlan(TemplateDiffResult result, {required bool dryRun}) {
    if (dryRun) {
      _log.info('Dry run: no files will be modified.');
    } else {
      _log.info('Template upgrade plan:');
    }
    _printCounts(result);
    if (dryRun) {
      _printFileGroup('Would create', result.added, '+');
      _printFileGroup('Would update', result.modified, '~');
    } else {
      _printFileGroup('Files to create', result.added, '+');
      _printFileGroup('Files to update', result.modified, '~');
    }
    if (!result.hasChanges) {
      _log.success('Project templates are up to date.');
    }
  }

  void reportSummary(TemplateDiffResult result) {
    _printCounts(result);
    _printFileGroup('Added files', result.added, '+');
    _printFileGroup('Modified files', result.modified, '~');
  }

  void _printCounts(TemplateDiffResult result) {
    _log.info('');
    _log.info('Summary:');
    _log.info('  added: ${result.added.length}');
    _log.info('  modified: ${result.modified.length}');
    _log.info('  unchanged: ${result.unchanged.length}');
  }

  void reportApplied(TemplateDiffResult result) {
    final count = result.added.length + result.modified.length;
    if (count == 0) return;
    final noun = count == 1 ? 'file' : 'files';
    _log.success('Upgraded $count template $noun.');
  }

  void _printFileGroup(
    String title,
    List<TemplateFileChange> files,
    String marker,
  ) {
    if (files.isEmpty) return;
    _log.info('');
    _log.info('$title:');
    for (final file in files) {
      _log.info('  $marker ${file.relativePath}');
    }
  }
}
