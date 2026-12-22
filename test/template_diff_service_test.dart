import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/services/project_file_writer.dart';
import 'package:rekeens_flutter_cli/services/template_diff_service.dart';
import 'package:rekeens_flutter_cli/services/template_service.dart';
import 'package:rekeens_flutter_cli/utils/template_resolver.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempRoot;
  late Directory project;
  late Directory templatePackage;
  late Directory fakeHome;
  late TemplateDiffService service;

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync('template_diff_test_');
    project = Directory(_join(tempRoot.path, 'sample_app'))..createSync();
    templatePackage = Directory(_join(tempRoot.path, 'template_package'))
      ..createSync();
    fakeHome = Directory(_join(tempRoot.path, 'home'))..createSync();
    _writeTemplatePackage(templatePackage.path);
    _writeProjectSkeleton(project.path);
    service = TemplateDiffService(
      templateResolver: TemplateResolver(homeDirectoryOverride: fakeHome.path),
      templatesRootOverride: templatePackage.path,
    );
  });

  tearDown(() {
    if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
  });

  group('TemplateDiffService.compare', () {
    test('detects identical files as unchanged', () async {
      _writeRenderedProjectFiles(project.path);

      final result = await service.compare(project.path);

      expect(result.hasChanges, isFalse);
      expect(result.added, isEmpty);
      expect(result.modified, isEmpty);
      expect(result.unchanged.length, 8);
    });

    test(
      'matches files rendered by the existing scaffolding pipeline',
      () async {
        final packageRoot = Directory.current.path;
        final realProject = Directory(_join(tempRoot.path, 'real_app'))
          ..createSync();
        Directory(_join(realProject.path, 'lib')).createSync(recursive: true);
        File(
          _join(realProject.path, 'pubspec.yaml'),
        ).writeAsStringSync('name: real_app\n');
        _writeProjectConfig(realProject.path);

        const templateService = TemplateService();
        await templateService.copyTemplate(
          sourceDir: _join(packageRoot, 'templates', 'base'),
          targetDir: realProject.path,
          variables: const {
            'project_name': 'real_app',
            'seed_color': '0xFF2196F3',
            'font_family': '',
            'use_material3': 'true',
          },
          conditions: const {'has_font': false, 'material3': true},
        );
        await ProjectFileWriter(
          templatesRootOverride: packageRoot,
        ).configureProjectFiles(realProject.path, const {
          'state_management': 'none',
          'router': 'none',
          'networking': 'none',
          'storage': 'none',
          'localization': false,
          'theme': 'material3',
        });

        final realService = TemplateDiffService(
          templateResolver: TemplateResolver(
            homeDirectoryOverride: fakeHome.path,
          ),
          templatesRootOverride: packageRoot,
        );
        final result = await realService.compare(realProject.path);

        expect(
          result.added.map((file) => file.relativePath),
          isEmpty,
          reason: 'No scaffolded files should be missing',
        );
        expect(
          result.modified.map((file) => file.relativePath),
          isEmpty,
          reason: 'Scaffolded files should match the rendered templates',
        );
        expect(result.hasChanges, isFalse);
      },
    );

    test('ignores line-ending-only differences', () async {
      _writeRenderedProjectFiles(project.path, lineEnding: '\r\n');

      final result = await service.compare(project.path);

      expect(result.hasChanges, isFalse);
    });

    test('detects modified files with a readable line diff', () async {
      _writeRenderedProjectFiles(project.path);
      _writeProjectFile(project.path, 'lib/main.dart', '// main old\n');

      final result = await service.compare(project.path);

      expect(result.modified.length, 1);
      final change = result.modified.single;
      expect(change.relativePath, 'lib/main.dart');
      expect(change.diff, contains('--- a/lib/main.dart'));
      expect(change.diff, contains('+++ b/lib/main.dart'));
      expect(change.diff, contains('@@'));
      expect(change.diff, contains('-// main old'));
      expect(change.diff, contains('+// main sample_app'));
    });

    test('detects missing template files as added', () async {
      _writeRenderedProjectFiles(project.path);
      File(
        _join(project.path, 'lib/app/theme/app_typography.dart'),
      ).deleteSync();

      final result = await service.compare(project.path);

      expect(result.added.length, 1);
      expect(
        result.added.single.relativePath,
        'lib/app/theme/app_typography.dart',
      );
    });

    test('strips .tpl suffixes from template target paths', () async {
      final result = await service.compare(project.path);
      final paths = result.files.map((file) => file.relativePath).toList();

      expect(paths, contains('lib/app/theme/app_typography.dart'));
      expect(paths, isNot(contains('lib/app/theme/app_typography.dart.tpl')));
    });

    test('does not compare or create user feature files', () async {
      final result = await service.compare(project.path);
      final paths = result.files.map((file) => file.relativePath).toList();

      expect(
        paths,
        isNot(contains('lib/features/home/presentation/pages/home_page.dart')),
      );
    });

    test('includes applicable bootstrap and core files', () async {
      _writeProjectConfig(
        project.path,
        stateManagement: 'bloc',
        networking: 'dio',
        storage: 'shared_preferences',
        localization: true,
      );

      final result = await service.compare(project.path);
      final paths = result.files.map((file) => file.relativePath).toSet();

      expect(paths, contains('lib/core/state/app_state.dart'));
      expect(paths, contains('lib/core/state/app_cubit.dart'));
      expect(paths, contains('l10n.yaml'));
      expect(paths, contains('lib/l10n/app_en.arb'));
      expect(paths, contains('lib/core/network/network_config.dart'));
      expect(paths, contains('lib/core/network/api_exception.dart'));
      expect(paths, contains('lib/core/network/dio_client.dart'));
      expect(paths, contains('lib/core/storage/key_value_storage.dart'));
      expect(
        paths,
        contains('lib/core/storage/shared_preferences_storage.dart'),
      );
      expect(paths, isNot(contains('lib/core/network/http_client.dart')));
      expect(paths, isNot(contains('lib/core/storage/secure_storage.dart')));
    });

    test('throws a helpful error when rekeens.yaml is missing', () async {
      File(_join(project.path, 'rekeens.yaml')).deleteSync();

      await expectLater(
        service.compare(project.path),
        throwsA(
          isA<TemplateDiffException>().having(
            (error) => error.message,
            'message',
            contains('rekeens.yaml not found'),
          ),
        ),
      );
    });

    test('throws a helpful error when rekeens.yaml is malformed', () async {
      File(
        _join(project.path, 'rekeens.yaml'),
      ).writeAsStringSync('not: [valid yaml\n');

      await expectLater(
        service.compare(project.path),
        throwsA(
          isA<TemplateDiffException>().having(
            (error) => error.message,
            'message',
            contains('Failed to parse rekeens.yaml'),
          ),
        ),
      );
    });

    test('throws a helpful error for invalid configuration values', () async {
      File(_join(project.path, 'rekeens.yaml')).writeAsStringSync('''
defaults:
  state_management: unsupported
''');

      await expectLater(
        service.compare(project.path),
        throwsA(
          isA<TemplateDiffException>().having(
            (error) => error.message,
            'message',
            contains('Invalid value "unsupported" for "state_management"'),
          ),
        ),
      );
    });

    test('throws a helpful error when the target is not a project', () async {
      final empty = Directory(_join(tempRoot.path, 'empty'))..createSync();

      await expectLater(
        service.compare(empty.path),
        throwsA(
          isA<TemplateDiffException>().having(
            (error) => error.message,
            'message',
            contains('pubspec.yaml'),
          ),
        ),
      );
    });
  });

  group('TemplateDiffService.upgrade', () {
    test('dry-run does not create or modify files', () async {
      _writeRenderedProjectFiles(project.path);
      _writeProjectFile(project.path, 'lib/main.dart', '// main old\n');
      File(
        _join(project.path, 'lib/app/theme/app_typography.dart'),
      ).deleteSync();

      final result = await service.upgrade(project.path, dryRun: true);

      expect(result.hasChanges, isTrue);
      expect(
        File(_join(project.path, 'lib/main.dart')).readAsStringSync(),
        '// main old\n',
      );
      expect(
        File(
          _join(project.path, 'lib/app/theme/app_typography.dart'),
        ).existsSync(),
        isFalse,
      );
    });

    test('compares and writes binary templates byte-for-byte', () async {
      final binaryTemplate = File(
        _join(templatePackage.path, 'templates', 'base/assets/logo.png'),
      );
      binaryTemplate.parent.createSync(recursive: true);
      binaryTemplate.writeAsBytesSync(const [0, 1, 2, 255]);

      final initial = await service.compare(project.path);
      final addedBinary = initial.added.firstWhere(
        (file) => file.relativePath == 'assets/logo.png',
      );
      expect(addedBinary.isText, isFalse);

      await service.apply(initial);
      final target = File(_join(project.path, 'assets/logo.png'));
      expect(target.readAsBytesSync(), const [0, 1, 2, 255]);

      target.writeAsBytesSync(const [0, 1, 2, 254]);
      final modified = await service.compare(project.path);
      final modifiedBinary = modified.modified.firstWhere(
        (file) => file.relativePath == 'assets/logo.png',
      );
      expect(modifiedBinary.diff, contains('binary file changed'));
    });

    test('writes updated and new files accurately with LF endings', () async {
      _writeRenderedProjectFiles(project.path);
      _writeProjectFile(project.path, 'lib/main.dart', '// main old\n');
      File(
        _join(project.path, 'lib/app/theme/app_typography.dart'),
      ).deleteSync();

      final result = await service.upgrade(project.path);

      expect(result.added.length, 1);
      expect(result.modified.length, 1);
      expect(
        File(_join(project.path, 'lib/main.dart')).readAsStringSync(),
        '// main sample_app\n',
      );
      final typographyBytes = File(
        _join(project.path, 'lib/app/theme/app_typography.dart'),
      ).readAsBytesSync();
      expect(String.fromCharCodes(typographyBytes), '// typography \n');
      expect(typographyBytes, isNot(contains(13)));
    });
  });
}

void _writeTemplatePackage(String root) {
  void write(String relativePath, String content) {
    final file = File(_join(root, 'templates', relativePath));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
  }

  write('base/lib/app/theme/app_colors.dart', '// colors {{seed_color}}\n');
  write(
    'base/lib/app/theme/app_typography.dart.tpl',
    '// typography {{font_family}}\n',
  );
  write(
    'base/lib/features/home/presentation/pages/home_page.dart',
    '// home {{project_name}}\n',
  );
  write('base/test/widget_test.dart', '// test {{project_name}}\n');

  write('bootstrap/main.dart.tpl', '// main {{project_name}}\n');
  write('bootstrap/app.dart.tpl', '// app {{project_name}}\n');
  write('bootstrap/router.dart.tpl', '// router\n');
  write('bootstrap/app_state.dart', '// state\n');
  write('bootstrap/app_cubit.dart', '// cubit\n');
  write('bootstrap/l10n.yaml', 'arb-dir: lib/l10n\n');
  write('bootstrap/app_en.arb', '{"appTitle": "{{project_name}}"}\n');

  write('core/failure.dart', '// failure\n');
  write('core/result.dart', '// result\n');
  write('core/exception_to_failure_mapper.dart', '// mapper\n');
  write('core/network_config.dart', '// network config\n');
  write('core/api_exception.dart', '// api exception\n');
  write('core/dio_client.dart', '// dio client\n');
  write('core/http_client.dart', '// http client\n');
  write('core/key_value_storage.dart', '// storage interface\n');
  write('core/shared_preferences_storage.dart', '// shared storage\n');
  write('core/secure_storage.dart', '// secure storage\n');
}

void _writeProjectSkeleton(String root) {
  Directory(_join(root, 'lib')).createSync(recursive: true);
  File(_join(root, 'pubspec.yaml')).writeAsStringSync('name: sample_app\n');
  _writeProjectConfig(root);
}

void _writeProjectConfig(
  String root, {
  String stateManagement = 'none',
  String networking = 'none',
  String storage = 'none',
  bool localization = false,
}) {
  File(_join(root, 'rekeens.yaml')).writeAsStringSync('''
defaults:
  architecture: feature-first
  state_management: $stateManagement
  router: none
  networking: $networking
  storage: $storage
  localization: $localization
  theme: material3
  seed_color: "0xFF2196F3"
  font_family: ''
''');
}

void _writeRenderedProjectFiles(String root, {String lineEnding = '\n'}) {
  final files = <String, String>{
    'lib/app/theme/app_colors.dart': '// colors 0xFF2196F3\n',
    'lib/app/theme/app_typography.dart': '// typography \n',
    'test/widget_test.dart': '// test sample_app\n',
    'lib/main.dart': '// main sample_app\n',
    'lib/app/app.dart': '// app sample_app\n',
    'lib/app/router.dart': '// router\n',
    'lib/core/errors/failure.dart': '// failure\n',
    'lib/core/errors/result.dart': '// result\n',
  };
  for (final entry in files.entries) {
    _writeProjectFile(
      root,
      entry.key,
      entry.value.replaceAll('\n', lineEnding),
    );
  }
}

void _writeProjectFile(String root, String relativePath, String content) {
  final file = File(_join(root, relativePath));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(content);
}

String _join(String first, [String? second, String? third]) {
  final parts = <String>[
    first,
    if (second != null) ...second.split('/'),
    if (third != null) ...third.split('/'),
  ];
  return p.joinAll(parts);
}
