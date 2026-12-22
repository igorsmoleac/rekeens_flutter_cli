import 'package:args/command_runner.dart';
import 'package:meta/meta.dart';
import 'package:rekeens_flutter_cli/config/config_loader.dart';
import 'package:rekeens_flutter_cli/config/hooks.dart';
import 'package:rekeens_flutter_cli/generators/datasource_generator.dart';
import 'package:rekeens_flutter_cli/generators/entity_generator.dart';
import 'package:rekeens_flutter_cli/generators/feature_generator.dart';
import 'package:rekeens_flutter_cli/generators/model_generator.dart';
import 'package:rekeens_flutter_cli/generators/provider_generator.dart';
import 'package:rekeens_flutter_cli/generators/repository_generator.dart';
import 'package:rekeens_flutter_cli/generators/screen_generator.dart';
import 'package:rekeens_flutter_cli/generators/service_generator.dart';
import 'package:rekeens_flutter_cli/generators/test_generator.dart';
import 'package:rekeens_flutter_cli/generators/usecase_generator.dart';

typedef GeneratorHandler = Future<void> Function(GenerateInvocation invocation);

final class GenerateInvocation {
  const GenerateInvocation({
    required this.positionalArguments,
    required this.commandUsage,
    required this.force,
    required this.dryRun,
    required this.withTests,
    required this.addFields,
    required this.removeFields,
    required this.baseUrl,
  });

  final List<String> positionalArguments;
  final String commandUsage;
  final bool force;
  final bool dryRun;
  final bool withTests;
  final List<String> addFields;
  final List<String> removeFields;
  final String? baseUrl;
}

class GenerateCommand extends Command<void> {
  GenerateCommand({
    HookRunner? hookRunner,
    String? workingDirectory,
    Map<String, GeneratorHandler>? generatorRegistry,
  }) : _hookRunner =
           hookRunner ?? HookRunner(workingDirectory: workingDirectory),
       _workingDirectory = workingDirectory,
       _generatorRegistry =
           generatorRegistry ?? _createDefaultGeneratorRegistry() {
    argParser.addFlag(
      'force',
      abbr: 'f',
      help: 'Overwrite existing files.',
      defaultsTo: false,
    );
    argParser.addFlag(
      'dry-run',
      abbr: 'n',
      help: 'Print planned actions without writing any files.',
      defaultsTo: false,
      negatable: false,
    );
    argParser.addFlag(
      'tests',
      help: 'Generate unit/widget test stubs alongside the component.',
      defaultsTo: true,
    );
    argParser.addFlag(
      'hooks',
      help: 'Run before/after generate hooks from rekeens.yaml.',
      defaultsTo: true,
    );
    argParser.addOption(
      'base-url',
      help:
          'Base URL for datasource templates (e.g. https://api.example.com). '
          'Falls back to rekeens.yaml `defaults.base-url`.',
    );
    argParser.addMultiOption(
      'add-field',
      help:
          'Update an existing model by adding a field (name:type). '
          'Repeatable, combinable with --remove-field.',
    );
    argParser.addMultiOption(
      'remove-field',
      help:
          'Update an existing model by removing a field (name). '
          'Repeatable, combinable with --add-field.',
    );
  }
  final HookRunner _hookRunner;
  final String? _workingDirectory;
  final Map<String, GeneratorHandler> _generatorRegistry;

  static const _supportedGeneratorTypes = <String>[
    'feature',
    'screen',
    'model',
    'repository',
    'service',
    'provider',
    'entity',
    'usecase',
    'datasource',
    'test',
  ];

  @visibleForTesting
  Map<String, GeneratorHandler> get generatorRegistry => _generatorRegistry;

  @override
  String get name => 'generate';

  @override
  String get description => 'Generate features, screens, models, etc.';

  @override
  String get invocation => 'rekeens generate <type> <name>';

  @override
  Future<void> run() async {
    final rest = argResults!.rest;
    if (rest.length < 2) {
      throw UsageException('Expected: rekeens generate <type> <name>', usage);
    }

    final type = rest[0];
    final force = argResults!['force'] as bool;
    final dryRun = argResults!['dry-run'] as bool;
    final withTests = argResults!['tests'] as bool;
    final hooksEnabled = argResults!['hooks'] as bool;
    final addFields = argResults!['add-field'] as List<String>;
    final removeFields = argResults!['remove-field'] as List<String>;

    if ((addFields.isNotEmpty || removeFields.isNotEmpty) && type != 'model') {
      throw UsageException(
        '--add-field/--remove-field are only supported for models.',
        usage,
      );
    }

    // The `test` generator takes <type> <feature> <name>, so the feature and
    // entity are shifted one position later than for the other generators.
    final isTestGenerator = type == 'test';
    final featureName = isTestGenerator
        ? (rest.length > 2 ? rest[2] : '')
        : rest[1];
    final entityName = isTestGenerator
        ? (rest.length > 3 ? rest[3] : null)
        : (rest.length > 2 ? rest[2] : null);

    final hookSet = hooksEnabled
        ? ConfigLoader.loadHooks(workingDirectory: _workingDirectory)
        : const HookSet();

    final context = HookContext(
      generatorType: type,
      featureName: featureName,
      entityName: entityName,
      dryRun: dryRun,
    );

    if (hooksEnabled && hookSet.beforeGenerate.isNotEmpty) {
      await _hookRunner.runHooks(hookSet.beforeGenerate, context);
    }

    await _runGenerator(
      type,
      rest,
      force,
      dryRun,
      withTests,
      addFields,
      removeFields,
    );

    if (hooksEnabled && hookSet.afterGenerate.isNotEmpty) {
      await _hookRunner.runHooks(hookSet.afterGenerate, context);
    }
  }

  Future<void> _runGenerator(
    String type,
    List<String> rest,
    bool force,
    bool dryRun,
    bool withTests,
    List<String> addFields,
    List<String> removeFields,
  ) async {
    final handler = _generatorRegistry[type];
    if (handler == null) {
      throw UsageException(
        'Unknown generator type "$type". Available: '
        '${_supportedGeneratorTypes.join(', ')}',
        usage,
      );
    }

    await handler(
      GenerateInvocation(
        positionalArguments: rest.sublist(1),
        commandUsage: usage,
        force: force,
        dryRun: dryRun,
        withTests: withTests,
        addFields: addFields,
        removeFields: removeFields,
        baseUrl: type == 'datasource' && rest.length >= 3
            ? _resolveBaseUrl()
            : null,
      ),
    );
  }

  static Map<String, GeneratorHandler> _createDefaultGeneratorRegistry() {
    return <String, GeneratorHandler>{
      'feature': (invocation) async {
        final generator = FeatureGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'screen': (invocation) async {
        _validateLength(
          invocation,
          2,
          'rekeens generate screen <feature_name> <screen_name>',
        );
        final generator = ScreenGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'model': (invocation) async {
        final updateMode =
            invocation.addFields.isNotEmpty ||
            invocation.removeFields.isNotEmpty;
        if (updateMode) {
          _validateLength(
            invocation,
            2,
            'rekeens generate model <feature_name> <model_name> '
            '(--add-field <name:type> | --remove-field <name>)',
          );
          if (invocation.positionalArguments.length > 2) {
            throw UsageException(
              'Positional fields cannot be combined with '
              '--add-field/--remove-field.',
              invocation.commandUsage,
            );
          }
          final generator = ModelGenerator();
          await generator.updateFields(
            invocation.positionalArguments[0],
            invocation.positionalArguments[1],
            addFields: invocation.addFields,
            removeFields: invocation.removeFields,
            dryRun: invocation.dryRun,
          );
          return;
        }
        _validateLength(
          invocation,
          2,
          'rekeens generate model <feature_name> <model_name> [field:type ...]',
        );
        final generator = ModelGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          fields: invocation.positionalArguments.length > 2
              ? invocation.positionalArguments.sublist(2)
              : null,
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'repository': (invocation) async {
        _validateLength(
          invocation,
          2,
          'rekeens generate repository <feature_name> <repository_name>',
        );
        final generator = RepositoryGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'service': (invocation) async {
        _validateLength(
          invocation,
          2,
          'rekeens generate service <feature_name> <service_name>',
        );
        final generator = ServiceGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'provider': (invocation) async {
        _validateLength(
          invocation,
          2,
          'rekeens generate provider <feature_name> <provider_name>',
        );
        final generator = ProviderGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'entity': (invocation) async {
        _validateLength(
          invocation,
          2,
          'rekeens generate entity <feature_name> <entity_name>',
        );
        final generator = EntityGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'usecase': (invocation) async {
        _validateLength(
          invocation,
          2,
          'rekeens generate usecase <feature_name> <usecase_name>',
        );
        final generator = UseCaseGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'datasource': (invocation) async {
        _validateLength(
          invocation,
          2,
          'rekeens generate datasource <feature_name> <datasource_name>',
        );
        final generator = DatasourceGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          baseUrl: invocation.baseUrl,
          force: invocation.force,
          dryRun: invocation.dryRun,
          withTests: invocation.withTests,
        );
      },
      'test': (invocation) async {
        if (invocation.positionalArguments.length != 3) {
          throw UsageException(
            'Expected: rekeens generate test <type> <feature_name> '
            '<component_name>',
            invocation.commandUsage,
          );
        }
        final generator = TestGenerator();
        await generator.generate(
          invocation.positionalArguments[0],
          invocation.positionalArguments[1],
          invocation.positionalArguments[2],
          force: invocation.force,
          dryRun: invocation.dryRun,
        );
      },
    };
  }

  static void _validateLength(
    GenerateInvocation invocation,
    int expected,
    String usageExample,
  ) {
    if (invocation.positionalArguments.length < expected) {
      throw UsageException('Expected: $usageExample', usageExample);
    }
  }

  /// Resolves the datasource base URL from (in priority order):
  /// 1. `--base-url` CLI flag
  /// 2. `rekeens.yaml` `defaults.base-url`
  /// 3. `null` (the generator will use its built-in placeholder)
  String? _resolveBaseUrl() {
    final flagValue = argResults!['base-url'] as String?;
    if (flagValue != null && flagValue.isNotEmpty) return flagValue;

    final config = ConfigLoader.load(workingDirectory: _workingDirectory);
    final configValue = config?['base-url'];
    if (configValue is String && configValue.isNotEmpty) return configValue;

    return null;
  }
}
