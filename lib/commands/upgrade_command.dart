import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:rekeens_flutter_cli/services/prompter_service.dart';
import 'package:rekeens_flutter_cli/services/template_diff_reporter.dart';
import 'package:rekeens_flutter_cli/services/template_diff_service.dart';
import 'package:rekeens_flutter_cli/utils/logger.dart';

class UpgradeCommand extends Command<void> {
  UpgradeCommand({
    TemplateDiffService? diffService,
    TemplateDiffReporter? reporter,
    PrompterService? prompter,
    Logger? log,
    bool? isInteractive,
  }) : _diffService = diffService ?? TemplateDiffService(),
       _reporter = reporter ?? TemplateDiffReporter(),
       _prompter = prompter ?? PrompterService(),
       _log = log ?? logger,
       _isInteractive = isInteractive ?? stdin.hasTerminal {
    argParser.addOption(
      'path',
      abbr: 'p',
      help: 'Path to the Flutter project to upgrade.',
      defaultsTo: '.',
    );
    argParser.addFlag(
      'dry-run',
      abbr: 'n',
      help: 'Show what would be created or updated without writing files.',
      defaultsTo: false,
      negatable: false,
    );
    argParser.addFlag(
      'force',
      abbr: 'f',
      help: 'Apply changes without asking for confirmation.',
      defaultsTo: false,
    );
  }

  final TemplateDiffService _diffService;
  final TemplateDiffReporter _reporter;
  final PrompterService _prompter;
  final Logger _log;
  final bool _isInteractive;

  @override
  String get name => 'upgrade';

  @override
  String get description =>
      'Apply scaffolding template updates to an existing project.';

  @override
  String get invocation => 'rekeens upgrade [options]';

  @override
  Future<void> run() async {
    if (argResults!.rest.isNotEmpty) {
      throw UsageException(
        'Unexpected arguments: ${argResults!.rest.join(' ')}',
        usage,
      );
    }

    final TemplateDiffResult result;
    try {
      result = await _diffService.compare(argResults!['path'] as String);
    } on TemplateDiffException catch (error) {
      throw UsageException(error.message, usage);
    }

    final dryRun = argResults!['dry-run'] as bool;
    _reporter.reportUpgradePlan(result, dryRun: dryRun);
    if (dryRun || !result.hasChanges) return;

    final force = argResults!['force'] as bool;
    if (!force && _isInteractive) {
      final confirmed = _prompter.askYesNo(
        'Apply these template changes?',
        defaultValue: false,
      );
      if (!confirmed) {
        _log.warn('Upgrade aborted; no files were modified.');
        return;
      }
    } else if (!force) {
      _log.info(
        'Non-interactive session detected; applying changes without confirmation.',
      );
    }

    await _diffService.apply(result);
    _reporter.reportApplied(result);
  }
}
