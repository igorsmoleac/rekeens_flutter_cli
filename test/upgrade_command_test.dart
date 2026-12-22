import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/commands/diff_templates_command.dart';
import 'package:rekeens_flutter_cli/commands/upgrade_command.dart';
import 'package:rekeens_flutter_cli/services/prompter_service.dart';
import 'package:rekeens_flutter_cli/services/template_diff_service.dart';
import 'package:rekeens_flutter_cli/utils/template_resolver.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempRoot;
  late Directory project;
  late Directory fakeHome;
  late String packageRoot;

  setUpAll(() {
    packageRoot = Directory.current.path;
  });

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync('upgrade_command_test_');
    project = Directory(p.join(tempRoot.path, 'sample_app'))..createSync();
    fakeHome = Directory(p.join(tempRoot.path, 'home'))..createSync();
    Directory(p.join(project.path, 'lib')).createSync(recursive: true);
    File(
      p.join(project.path, 'pubspec.yaml'),
    ).writeAsStringSync('name: sample_app\n');
    File(p.join(project.path, 'rekeens.yaml')).writeAsStringSync('''
defaults:
  architecture: feature-first
  state_management: none
  router: none
  networking: none
  storage: none
  localization: false
  theme: material3
  seed_color: "0xFF2196F3"
  font_family: ''
''');
  });

  tearDown(() {
    if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
  });

  TemplateDiffService makeService() {
    return TemplateDiffService(
      templateResolver: TemplateResolver(homeDirectoryOverride: fakeHome.path),
      templatesRootOverride: packageRoot,
    );
  }

  CommandRunner<void> makeRunner({
    bool isInteractive = false,
    PrompterService? prompter,
  }) {
    final service = makeService();
    return CommandRunner<void>('rekeens', 'test runner')
      ..addCommand(DiffTemplatesCommand(diffService: service))
      ..addCommand(
        UpgradeCommand(
          diffService: service,
          isInteractive: isInteractive,
          prompter: prompter,
        ),
      );
  }

  Future<String> captureOutput(Future<void> Function() body) async {
    final bytes = <int>[];
    await IOOverrides.runZoned(
      () async => await body(),
      stdout: () => _MemoryStdout(bytes),
      stderr: () => _MemoryStdout(bytes),
    );
    return utf8.decode(bytes);
  }

  test('upgrade --dry-run does not write or modify files', () async {
    await makeRunner().run(['upgrade', '--path', project.path, '--dry-run']);

    expect(
      File(p.join(project.path, 'lib', 'main.dart')).existsSync(),
      isFalse,
    );
    expect(
      File(
        p.join(project.path, 'lib', 'app', 'theme', 'app_typography.dart'),
      ).existsSync(),
      isFalse,
    );
  });

  test(
    'upgrade accepts short flags and dry-run still does not write',
    () async {
      await makeRunner().run(['upgrade', '-p', project.path, '-n']);

      expect(
        File(p.join(project.path, 'lib', 'main.dart')).existsSync(),
        isFalse,
      );
    },
  );

  test('upgrade writes rendered templates when not a dry-run', () async {
    await makeRunner().run(['upgrade', '--path', project.path]);

    final mainFile = File(p.join(project.path, 'lib', 'main.dart'));
    expect(mainFile.existsSync(), isTrue);
    final mainBytes = mainFile.readAsBytesSync();
    expect(String.fromCharCodes(mainBytes), contains('runApp(const App())'));
    expect(mainBytes, isNot(contains(13)));

    final typographyFile = File(
      p.join(project.path, 'lib', 'app', 'theme', 'app_typography.dart'),
    );
    expect(typographyFile.existsSync(), isTrue);
    expect(
      File(
        p.join(project.path, 'lib', 'app', 'theme', 'app_typography.dart.tpl'),
      ).existsSync(),
      isFalse,
    );
    expect(
      File(
        p.join(
          project.path,
          'lib',
          'features',
          'home',
          'presentation',
          'pages',
          'home_page.dart',
        ),
      ).existsSync(),
      isFalse,
    );
  });

  test('upgrade --force writes rendered templates', () async {
    await makeRunner().run(['upgrade', '-p', project.path, '-f']);

    expect(File(p.join(project.path, 'lib', 'main.dart')).existsSync(), isTrue);
  });

  test(
    'upgrade renders infrastructure applicable to the project options',
    () async {
      File(p.join(project.path, 'rekeens.yaml')).writeAsStringSync('''
defaults:
  architecture: feature-first
  state_management: bloc
  router: go_router
  networking: dio
  storage: secure_storage
  localization: true
  theme: material3
  seed_color: "0xFF2196F3"
  font_family: ''
''');

      await makeRunner().run(['upgrade', '-p', project.path, '-f']);

      expect(
        File(
          p.join(project.path, 'lib', 'core', 'state', 'app_cubit.dart'),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          p.join(project.path, 'lib', 'core', 'network', 'dio_client.dart'),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          p.join(project.path, 'lib', 'core', 'storage', 'secure_storage.dart'),
        ).existsSync(),
        isTrue,
      );
      expect(File(p.join(project.path, 'l10n.yaml')).existsSync(), isTrue);
      expect(
        File(
          p.join(project.path, 'lib', 'l10n', 'app_en.arb'),
        ).readAsStringSync(),
        contains('"appTitle": "sample_app"'),
      );
      expect(
        File(p.join(project.path, 'lib', 'main.dart')).readAsStringSync(),
        contains('BlocProvider<AppCubit>'),
      );
      expect(
        File(
          p.join(project.path, 'lib', 'app', 'router.dart'),
        ).readAsStringSync(),
        contains('GoRouter'),
      );
    },
  );

  test('diff-templates never writes files', () async {
    await makeRunner().run(['diff-templates', '--path', project.path]);

    expect(
      File(p.join(project.path, 'lib', 'main.dart')).existsSync(),
      isFalse,
    );
  });

  test('diff-templates prints a summary and unified-like diff', () async {
    await makeRunner().run(['upgrade', '-p', project.path, '-f']);
    final mainFile = File(p.join(project.path, 'lib', 'main.dart'));
    mainFile.writeAsStringSync(
      '${mainFile.readAsStringSync()}// local change\n',
    );

    final output = await captureOutput(
      () => makeRunner().run(['diff-templates', '--path', project.path]),
    );

    expect(output, contains('Summary:'));
    expect(output, contains('modified: 1'));
    expect(output, contains('unchanged:'));
    expect(output, contains('Diffs:'));
    expect(output, contains('--- a/lib/main.dart'));
    expect(output, contains('+++ b/lib/main.dart'));
    expect(output, contains('-// local change'));
  });

  test('interactive upgrade aborts when the user declines', () async {
    final output = StringBuffer();
    final prompter = PrompterService(output: output, readLine: () => 'n');

    await makeRunner(
      isInteractive: true,
      prompter: prompter,
    ).run(['upgrade', '--path', project.path]);

    expect(output.toString(), contains('Apply these template changes?'));
    expect(
      File(p.join(project.path, 'lib', 'main.dart')).existsSync(),
      isFalse,
    );
  });

  test('invalid project errors surface as UsageException', () async {
    File(p.join(project.path, 'rekeens.yaml')).deleteSync();

    await expectLater(
      makeRunner().run(['diff-templates', '--path', project.path]),
      throwsA(
        isA<UsageException>().having(
          (error) => error.message,
          'message',
          contains('rekeens.yaml not found'),
        ),
      ),
    );
  });
}

class _MemoryStdout implements Stdout {
  _MemoryStdout(this._bytes);

  final List<int> _bytes;

  @override
  void write(Object? object) {
    if (object is List<int>) {
      _bytes.addAll(object);
    } else {
      _bytes.addAll(utf8.encode('$object'));
    }
  }

  @override
  void writeln([Object? object = '']) {
    write(object);
    _bytes.add(10);
  }

  @override
  bool get supportsAnsiEscapes => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
