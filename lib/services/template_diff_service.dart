import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/config/config_loader.dart';
import 'package:rekeens_flutter_cli/services/template_service.dart';
import 'package:rekeens_flutter_cli/utils/simple_line_diff.dart';
import 'package:rekeens_flutter_cli/utils/template_resolver.dart';
import 'package:yaml/yaml.dart';

enum TemplateFileStatus { added, modified, unchanged }

class TemplateFileChange {
  const TemplateFileChange({
    required this.relativePath,
    required this.status,
    required this.isText,
    this.diff,
  });

  final String relativePath;
  final TemplateFileStatus status;
  final bool isText;
  final String? diff;
}

class TemplateDiffResult {
  TemplateDiffResult._({
    required this.projectPath,
    required List<TemplateFileChange> files,
    required Map<String, _RenderedTemplateFile> renderedFiles,
  }) : files = List.unmodifiable(files),
       _renderedFiles = Map.unmodifiable(renderedFiles);

  final String projectPath;
  final List<TemplateFileChange> files;
  final Map<String, _RenderedTemplateFile> _renderedFiles;

  List<TemplateFileChange> get added => files
      .where((file) => file.status == TemplateFileStatus.added)
      .toList(growable: false);

  List<TemplateFileChange> get modified => files
      .where((file) => file.status == TemplateFileStatus.modified)
      .toList(growable: false);

  List<TemplateFileChange> get unchanged => files
      .where((file) => file.status == TemplateFileStatus.unchanged)
      .toList(growable: false);

  bool get hasChanges => added.isNotEmpty || modified.isNotEmpty;
}

class TemplateDiffException implements Exception {
  const TemplateDiffException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TemplateDiffService {
  TemplateDiffService({
    TemplateService? templateService,
    TemplateResolver? templateResolver,
    this.templatesRootOverride,
  }) : _templateService = templateService ?? const TemplateService(),
       _templateResolver = templateResolver ?? const TemplateResolver();

  final TemplateService _templateService;
  final TemplateResolver _templateResolver;
  final String? templatesRootOverride;

  Future<TemplateDiffResult> compare(String projectPath) async {
    final resolvedProjectPath = p.normalize(p.absolute(projectPath));
    final projectName = _loadProjectName(resolvedProjectPath);
    final config = _loadProjectConfig(resolvedProjectPath);
    final options = _ProjectTemplateOptions.fromConfig(config);
    final renderedFiles = await _renderProjectTemplates(
      projectName: projectName,
      projectPath: resolvedProjectPath,
      options: options,
    );

    final changes = <TemplateFileChange>[];
    for (final renderedFile in renderedFiles.values) {
      changes.add(await _compareFile(resolvedProjectPath, renderedFile));
    }

    return TemplateDiffResult._(
      projectPath: resolvedProjectPath,
      files: changes,
      renderedFiles: renderedFiles,
    );
  }

  Future<void> apply(TemplateDiffResult result) async {
    for (final change in result.files) {
      if (change.status == TemplateFileStatus.unchanged) continue;
      final renderedFile = result._renderedFiles[change.relativePath];
      if (renderedFile == null) {
        throw StateError(
          'Rendered content is missing for ${change.relativePath}.',
        );
      }

      final targetFile = File(
        _targetPath(result.projectPath, change.relativePath),
      );
      final parent = targetFile.parent;
      if (!parent.existsSync()) {
        parent.createSync(recursive: true);
      }

      if (renderedFile.isText) {
        await targetFile.writeAsString(renderedFile.textContent!);
      } else {
        await targetFile.writeAsBytes(renderedFile.binaryContent!);
      }
    }
  }

  Future<TemplateDiffResult> upgrade(
    String projectPath, {
    bool dryRun = false,
  }) async {
    final result = await compare(projectPath);
    if (!dryRun) {
      await apply(result);
    }
    return result;
  }

  Future<TemplateFileChange> _compareFile(
    String projectPath,
    _RenderedTemplateFile renderedFile,
  ) async {
    final targetPath = _targetPath(projectPath, renderedFile.relativePath);
    final entityType = FileSystemEntity.typeSync(targetPath);
    if (entityType == FileSystemEntityType.notFound) {
      return TemplateFileChange(
        relativePath: renderedFile.relativePath,
        status: TemplateFileStatus.added,
        isText: renderedFile.isText,
      );
    }
    if (entityType != FileSystemEntityType.file) {
      throw TemplateDiffException(
        'Cannot upgrade ${renderedFile.relativePath}: '
        '$targetPath exists but is not a file.',
      );
    }

    final targetFile = File(targetPath);
    var isModified = false;
    String? diff;

    if (renderedFile.isText) {
      final existingContent = _normalizeLineEndings(
        await targetFile.readAsString(),
      );
      final renderedContent = renderedFile.textContent!;
      isModified = existingContent != renderedContent;
      if (isModified) {
        diff = createUnifiedLineDiff(
          oldContent: existingContent,
          newContent: renderedContent,
          oldLabel: 'a/${renderedFile.relativePath}',
          newLabel: 'b/${renderedFile.relativePath}',
        );
      }
    } else {
      final existingBytes = await targetFile.readAsBytes();
      isModified = !_bytesEqual(existingBytes, renderedFile.binaryContent!);
      if (isModified) {
        diff = '(binary file changed; line diff is not available)';
      }
    }

    return TemplateFileChange(
      relativePath: renderedFile.relativePath,
      status: isModified
          ? TemplateFileStatus.modified
          : TemplateFileStatus.unchanged,
      isText: renderedFile.isText,
      diff: diff,
    );
  }

  Future<Map<String, _RenderedTemplateFile>> _renderProjectTemplates({
    required String projectName,
    required String projectPath,
    required _ProjectTemplateOptions options,
  }) async {
    final renderedFiles = <String, _RenderedTemplateFile>{};

    void addFile(_RenderedTemplateFile file) {
      if (renderedFiles.containsKey(file.relativePath)) {
        throw TemplateDiffException(
          'Multiple templates resolve to ${file.relativePath}.',
        );
      }
      renderedFiles[file.relativePath] = file;
    }

    await _addBaseTemplates(
      addFile: addFile,
      projectName: projectName,
      projectPath: projectPath,
      options: options,
    );
    await _addBootstrapTemplates(
      addFile: addFile,
      projectName: projectName,
      projectPath: projectPath,
      options: options,
    );
    await _addCoreTemplates(
      addFile: addFile,
      projectPath: projectPath,
      options: options,
    );

    final entries =
        renderedFiles.entries
            .where((entry) => !_isUserFeaturePath(entry.key))
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    return {for (final entry in entries) entry.key: entry.value};
  }

  Future<void> _addBaseTemplates({
    required void Function(_RenderedTemplateFile) addFile,
    required String projectName,
    required String projectPath,
    required _ProjectTemplateOptions options,
  }) async {
    final baseDir = await _templateResolver.resolve(
      category: 'base',
      workingDirectory: projectPath,
      packageRootOverride: templatesRootOverride,
    );
    final source = Directory(baseDir);
    final sourceFiles = <File>[];
    await for (final entity in source.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File) sourceFiles.add(entity);
    }
    sourceFiles.sort((a, b) => a.path.compareTo(b.path));

    final variables = <String, String>{
      'project_name': projectName,
      'seed_color': options.seedColor,
      'font_family': options.fontFamily,
      'use_material3': options.theme == 'material3' ? 'true' : 'false',
    };
    final conditions = <String, bool>{
      'has_font': options.fontFamily.isNotEmpty,
      'material3': options.theme == 'material3',
    };

    for (final sourceFile in sourceFiles) {
      var relativePath = _toPosixPath(
        p.relative(sourceFile.path, from: source.path),
      );
      relativePath = _templateService.stripTemplateSuffix(relativePath);
      variables.forEach((key, value) {
        relativePath = relativePath.replaceAll('{{$key}}', value);
      });

      if (_templateService.isTextFile(sourceFile.path)) {
        final content = await _templateService.renderFileContent(
          sourcePath: sourceFile.path,
          variables: variables,
          conditions: conditions,
        );
        addFile(
          _RenderedTemplateFile.text(
            relativePath: relativePath,
            content: _normalizeLineEndings(content),
          ),
        );
      } else {
        addFile(
          _RenderedTemplateFile.binary(
            relativePath: relativePath,
            content: await sourceFile.readAsBytes(),
          ),
        );
      }
    }
  }

  Future<void> _addBootstrapTemplates({
    required void Function(_RenderedTemplateFile) addFile,
    required String projectName,
    required String projectPath,
    required _ProjectTemplateOptions options,
  }) async {
    final bootstrapDir = await _templateResolver.resolve(
      category: 'bootstrap',
      workingDirectory: projectPath,
      packageRootOverride: templatesRootOverride,
    );
    final variables = <String, String>{'project_name': projectName};
    final conditions = <String, bool>{
      'riverpod': options.stateManagement == 'riverpod',
      'bloc': options.stateManagement == 'bloc',
      'none': options.stateManagement == 'none',
      'go_router': options.router == 'go_router',
      'material3': options.theme == 'material3',
      'l10n': options.localization,
    };

    Future<void> render(String fileName, String targetPath) async {
      addFile(
        await _renderTextTemplate(
          sourceDir: bootstrapDir,
          fileName: fileName,
          targetPath: targetPath,
          variables: variables,
          conditions: conditions,
        ),
      );
    }

    await render('main.dart', 'lib/main.dart');
    if (options.stateManagement == 'bloc') {
      await render('app_state.dart', 'lib/core/state/app_state.dart');
      await render('app_cubit.dart', 'lib/core/state/app_cubit.dart');
    }
    await render('app.dart', 'lib/app/app.dart');
    await render('router.dart', 'lib/app/router.dart');

    if (options.localization) {
      await render('l10n.yaml', 'l10n.yaml');
      await render('app_en.arb', 'lib/l10n/app_en.arb');
    }
  }

  Future<void> _addCoreTemplates({
    required void Function(_RenderedTemplateFile) addFile,
    required String projectPath,
    required _ProjectTemplateOptions options,
  }) async {
    final coreDir = await _templateResolver.resolve(
      category: 'core',
      workingDirectory: projectPath,
      packageRootOverride: templatesRootOverride,
    );
    const variables = <String, String>{};
    const conditions = <String, bool>{};

    Future<void> render(String fileName, String targetPath) async {
      addFile(
        await _renderTextTemplate(
          sourceDir: coreDir,
          fileName: fileName,
          targetPath: targetPath,
          variables: variables,
          conditions: conditions,
        ),
      );
    }

    await render('failure.dart', 'lib/core/errors/failure.dart');
    await render('result.dart', 'lib/core/errors/result.dart');

    if (options.networking != 'none') {
      await render(
        'exception_to_failure_mapper.dart',
        'lib/core/errors/exception_to_failure_mapper.dart',
      );
      await render(
        'network_config.dart',
        'lib/core/network/network_config.dart',
      );
      await render('api_exception.dart', 'lib/core/network/api_exception.dart');
      final clientFile = options.networking == 'dio'
          ? 'dio_client.dart'
          : 'http_client.dart';
      await render(clientFile, 'lib/core/network/$clientFile');
    }

    if (options.storage != 'none') {
      await render(
        'key_value_storage.dart',
        'lib/core/storage/key_value_storage.dart',
      );
      final storageFile = options.storage == 'shared_preferences'
          ? 'shared_preferences_storage.dart'
          : 'secure_storage.dart';
      await render(storageFile, 'lib/core/storage/$storageFile');
    }
  }

  Future<_RenderedTemplateFile> _renderTextTemplate({
    required String sourceDir,
    required String fileName,
    required String targetPath,
    required Map<String, String> variables,
    required Map<String, bool> conditions,
  }) async {
    final content = await _templateService.renderFileContent(
      sourcePath: p.join(sourceDir, fileName),
      variables: variables,
      conditions: conditions,
    );
    return _RenderedTemplateFile.text(
      relativePath: targetPath,
      content: _normalizeLineEndings(content),
    );
  }

  String _loadProjectName(String projectPath) {
    final projectDirectory = Directory(projectPath);
    if (!projectDirectory.existsSync()) {
      throw TemplateDiffException('Project directory not found: $projectPath');
    }

    final pubspecFile = File(p.join(projectPath, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      throw TemplateDiffException(
        'Not a Flutter project: pubspec.yaml was not found in $projectPath.',
      );
    }
    Object? pubspec;
    try {
      pubspec = loadYaml(pubspecFile.readAsStringSync());
    } catch (error) {
      throw TemplateDiffException(
        'Failed to parse ${pubspecFile.path}: $error',
      );
    }

    final name = pubspec is Map ? pubspec['name'] : null;
    if (name is! String || !RegExp(r'^[a-z_][a-z0-9_]*$').hasMatch(name)) {
      throw TemplateDiffException(
        'Could not determine a valid Dart project name from '
        '${pubspecFile.path}.',
      );
    }
    return name;
  }

  Map<String, dynamic> _loadProjectConfig(String projectPath) {
    try {
      return ConfigLoader.loadProjectDefaults(workingDirectory: projectPath);
    } on FormatException catch (error) {
      throw TemplateDiffException(error.message);
    }
  }

  String _targetPath(String projectPath, String relativePath) {
    return p.joinAll([projectPath, ...relativePath.split('/')]);
  }

  bool _isUserFeaturePath(String relativePath) {
    return relativePath.startsWith('lib/features/');
  }

  String _toPosixPath(String path) {
    return p.posix.joinAll(p.split(path));
  }

  String _normalizeLineEndings(String content) {
    return content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  }

  bool _bytesEqual(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }
}

class _ProjectTemplateOptions {
  const _ProjectTemplateOptions({
    required this.stateManagement,
    required this.router,
    required this.networking,
    required this.storage,
    required this.localization,
    required this.theme,
    required this.seedColor,
    required this.fontFamily,
  });

  factory _ProjectTemplateOptions.fromConfig(Map<String, dynamic> config) {
    final architecture = _stringOption(config, 'architecture', 'feature-first');
    final stateManagement = _stringOption(
      config,
      'state_management',
      'riverpod',
    );
    final router = _stringOption(config, 'router', 'go_router');
    final networking = _stringOption(config, 'networking', 'dio');
    final storage = _stringOption(config, 'storage', 'shared_preferences');
    final theme = _stringOption(config, 'theme', 'material3');

    _validateOption('architecture', architecture, const ['feature-first']);
    _validateOption('state_management', stateManagement, const [
      'riverpod',
      'bloc',
      'none',
    ]);
    _validateOption('router', router, const ['go_router', 'none']);
    _validateOption('networking', networking, const ['dio', 'http', 'none']);
    _validateOption('storage', storage, const [
      'shared_preferences',
      'secure_storage',
      'none',
    ]);
    _validateOption('theme', theme, const ['material3', 'material2']);

    return _ProjectTemplateOptions(
      stateManagement: stateManagement,
      router: router,
      networking: networking,
      storage: storage,
      localization: _boolOption(config, 'localization', false),
      theme: theme,
      seedColor: _normalizeSeedColor(config['seed_color']),
      fontFamily: config['font_family']?.toString() ?? '',
    );
  }

  final String stateManagement;
  final String router;
  final String networking;
  final String storage;
  final bool localization;
  final String theme;
  final String seedColor;
  final String fontFamily;

  static String _stringOption(
    Map<String, dynamic> config,
    String key,
    String fallback,
  ) {
    final value = config[key];
    if (value == null) return fallback;
    return value.toString();
  }

  static bool _boolOption(
    Map<String, dynamic> config,
    String key,
    bool fallback,
  ) {
    final value = config[key];
    if (value == null) return fallback;
    if (value is bool) return value;
    if (value is String) {
      final normalized = value.toLowerCase();
      if (normalized == 'true') return true;
      if (normalized == 'false') return false;
    }
    throw TemplateDiffException(
      'Invalid value "$value" for "$key" in rekeens.yaml. '
      'Expected true or false.',
    );
  }

  static void _validateOption(String key, String value, List<String> allowed) {
    if (allowed.contains(value)) return;
    throw TemplateDiffException(
      'Invalid value "$value" for "$key" in rekeens.yaml. '
      'Available: ${allowed.join(', ')}',
    );
  }

  static String _normalizeSeedColor(Object? value) {
    if (value == null) return '0xFF2196F3';
    if (value is int) {
      return '0x${value.toRadixString(16).toUpperCase().padLeft(8, '0')}';
    }

    var hex = value.toString().trim();
    if (hex.startsWith('#')) hex = hex.substring(1);
    if (hex.startsWith('0x') || hex.startsWith('0X')) {
      hex = hex.substring(2);
    }
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    if (hex.length != 8 || !RegExp(r'^[0-9A-Fa-f]{8}$').hasMatch(hex)) {
      throw TemplateDiffException(
        'Invalid seed color "$value" in rekeens.yaml. Expected 6 or 8 '
        'hex digits (for example 0xFF2196F3 or #2196F3).',
      );
    }
    return '0x${hex.toUpperCase()}';
  }
}

class _RenderedTemplateFile {
  const _RenderedTemplateFile.text({
    required this.relativePath,
    required String content,
  }) : textContent = content,
       binaryContent = null,
       isText = true;

  const _RenderedTemplateFile.binary({
    required this.relativePath,
    required List<int> content,
  }) : textContent = null,
       binaryContent = content,
       isText = false;

  final String relativePath;
  final String? textContent;
  final List<int>? binaryContent;
  final bool isText;
}
