import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/config/config_loader.dart';
import 'package:rekeens_flutter_cli/config/hooks.dart';
import 'package:rekeens_flutter_cli/services/options_resolver.dart';
import 'package:rekeens_flutter_cli/services/project_scaffolder.dart';
import 'package:rekeens_flutter_cli/utils/dependency_resolver.dart';
import 'package:rekeens_flutter_cli/utils/logger.dart';

class CreateCommand extends Command<void> {
  CreateCommand({
    OptionsResolver? optionsResolver,
    ProjectScaffolder? scaffolder,
    HookRunner? hookRunner,
    String? workingDirectory,
  }) : _optionsResolver =
           optionsResolver ??
           OptionsResolver(workingDirectory: workingDirectory),
       _scaffolder =
           scaffolder ?? ProjectScaffolder(workingDirectory: workingDirectory),
       _hookRunner =
           hookRunner ?? HookRunner(workingDirectory: workingDirectory),
       _workingDirectory = workingDirectory {
    argParser.addOption(
      'preset',
      help: 'Use a preset configuration (minimal, mobile, full)',
    );
    argParser.addFlag(
      'verbose',
      abbr: 'v',
      help: 'Enable verbose output.',
      defaultsTo: false,
    );
    argParser.addFlag(
      'dry-run',
      abbr: 'n',
      help: 'Show what would be done without making changes.',
      defaultsTo: false,
    );
    argParser.addFlag(
      'hooks',
      help: 'Run before/after create hooks from rekeens.yaml.',
      defaultsTo: true,
    );
    argParser.addFlag(
      'codegen',
      help: 'Add build_runner, freezed, json_serializable as dev dependencies.',
      defaultsTo: false,
    );
    argParser.addOption(
      'platforms',
      help: 'Comma-separated list: android,ios,windows,linux,macos,web',
    );
    argParser.addOption(
      'architecture',
      help: 'Architecture type (feature-first)',
    );
    argParser.addOption(
      'state-management',
      help: 'State management (riverpod, bloc, none)',
    );
    argParser.addOption('router', help: 'Router (go_router, none)');
    argParser.addOption('networking', help: 'Networking (dio, http, none)');
    argParser.addOption(
      'storage',
      help: 'Local storage (shared_preferences, secure_storage, none)',
    );
    argParser.addFlag(
      'localization',
      help: 'Enable localization',
      defaultsTo: false,
    );
    argParser.addOption('theme', help: 'Theme (material3, material2)');
    argParser.addOption(
      'seed-color',
      help:
          'Seed color hex (e.g. 0xFF2196F3 or #2196F3) for ColorScheme.fromSeed',
    );
    argParser.addOption(
      'font-family',
      help: 'Font family name (e.g. Roboto). Empty = system default.',
    );
    argParser.addFlag(
      'pin-versions',
      help: 'Pin dependency versions with --exact (reproducible installs)',
      defaultsTo: false,
    );
  }

  final OptionsResolver _optionsResolver;
  final ProjectScaffolder _scaffolder;
  final HookRunner _hookRunner;
  final String? _workingDirectory;

  @override
  String get name => 'create';

  @override
  String get description => 'Create a new Flutter project with custom setup.';

  @override
  String get invocation => 'rekeens create <project_name> [options]';

  @override
  Future<void> run() async {
    final projectName = _readProjectName();
    final options = _optionsResolver.resolve(argResults!, usage: usage);
    final dryRun = argResults!['dry-run'] as bool;
    final hooksEnabled = argResults!['hooks'] as bool;

    logger.info('Selected options:');
    options.forEach((key, value) => logger.detail('  $key: $value'));

    final hookSet = hooksEnabled
        ? ConfigLoader.loadHooks(workingDirectory: _workingDirectory)
        : const HookSet();
    final parentDirectory = _parentDirectory();
    final projectDirectory = p.normalize(p.join(parentDirectory, projectName));
    final beforeContext = HookContext(
      generatorType: 'create',
      featureName: projectName,
      projectName: projectName,
      workingDirectory: parentDirectory,
      dryRun: dryRun,
    );
    final afterContext = HookContext(
      generatorType: 'create',
      featureName: projectName,
      projectName: projectName,
      workingDirectory: projectDirectory,
      dryRun: dryRun,
    );

    if (hooksEnabled && hookSet.beforeCreate.isNotEmpty) {
      await _hookRunner.runHooks(hookSet.beforeCreate, beforeContext);
    }

    if (dryRun) {
      _printDryRun(projectName, options);
    } else {
      logger.info('Creating Flutter project "$projectName"...');
      await _scaffolder.scaffold(projectName, options);
    }

    if (hooksEnabled && hookSet.afterCreate.isNotEmpty) {
      await _hookRunner.runHooks(hookSet.afterCreate, afterContext);
    }

    if (!dryRun) {
      logger.success('Project created successfully.');
    }
  }

  String _parentDirectory() {
    return p.normalize(p.absolute(_workingDirectory ?? Directory.current.path));
  }

  String _readProjectName() {
    final rest = argResults!.rest;
    if (rest.isEmpty) {
      throw UsageException('Project name is required.', usage);
    }
    if (rest.length > 1) {
      throw UsageException(
        'Too many arguments. Expected only one project name.',
        usage,
      );
    }

    final projectName = rest.first;
    if (!_isValidProjectName(projectName)) {
      throw UsageException(
        'Invalid project name "$projectName".\n'
        'Project name must start with a lowercase letter or underscore, '
        'and contain only lowercase letters, digits, and underscores.',
        usage,
      );
    }

    final verbose = argResults!['verbose'] as bool;
    if (verbose) {
      logger.detail('Verbose mode enabled.');
    }

    return projectName;
  }

  void _printDryRun(String projectName, Map<String, dynamic> options) {
    final dependencies = DependencyResolver.resolve(options);
    final devDependencies = DependencyResolver.resolveDevDependencies(
      includeCodegen: options['codegen'] as bool? ?? false,
    );
    logger.info('');
    logger.info('Dry run: no changes will be made.');
    logger.info('Would create project "$projectName" with the above options.');
    if (dependencies.isNotEmpty) {
      logger.info('Would add dependencies: ${dependencies.join(', ')}');
    } else {
      logger.info('Would not add any dependencies.');
    }
    if (devDependencies.isNotEmpty) {
      logger.info('Would add dev_dependencies: ${devDependencies.join(', ')}');
    }
  }

  bool _isValidProjectName(String name) {
    final regex = RegExp(r'^[a-z_][a-z0-9_]*$');
    return regex.hasMatch(name);
  }
}
