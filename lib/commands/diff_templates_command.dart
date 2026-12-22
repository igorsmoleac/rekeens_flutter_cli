import 'package:args/command_runner.dart';
import 'package:rekeens_flutter_cli/services/template_diff_reporter.dart';
import 'package:rekeens_flutter_cli/services/template_diff_service.dart';

class DiffTemplatesCommand extends Command<void> {
  DiffTemplatesCommand({
    TemplateDiffService? diffService,
    TemplateDiffReporter? reporter,
  }) : _diffService = diffService ?? TemplateDiffService(),
       _reporter = reporter ?? TemplateDiffReporter() {
    argParser.addOption(
      'path',
      abbr: 'p',
      help: 'Path to the Flutter project to compare.',
      defaultsTo: '.',
    );
  }

  final TemplateDiffService _diffService;
  final TemplateDiffReporter _reporter;

  @override
  String get name => 'diff-templates';

  @override
  String get description =>
      'Compare project files against the current scaffolding templates.';

  @override
  String get invocation => 'rekeens diff-templates [options]';

  @override
  Future<void> run() async {
    if (argResults!.rest.isNotEmpty) {
      throw UsageException(
        'Unexpected arguments: ${argResults!.rest.join(' ')}',
        usage,
      );
    }
    try {
      final result = await _diffService.compare(argResults!['path'] as String);
      _reporter.reportDiff(result);
    } on TemplateDiffException catch (error) {
      throw UsageException(error.message, usage);
    }
  }
}
