import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/commands/create_command.dart';
import 'package:rekeens_flutter_cli/config/hooks.dart';
import 'package:rekeens_flutter_cli/services/options_resolver.dart';
import 'package:rekeens_flutter_cli/services/project_scaffolder.dart';
import 'package:test/test.dart';

void main() {
  group('CreateCommand', () {
    test('throws UsageException when project name is missing', () async {
      final command = CreateCommand();
      final runner = CommandRunner<void>('test', 'test runner')
        ..addCommand(command);

      expect(() => runner.run(['create']), throwsA(isA<UsageException>()));
    });

    test('throws UsageException for invalid project name', () async {
      final command = CreateCommand();
      final runner = CommandRunner<void>('test', 'test runner')
        ..addCommand(command);

      expect(
        () => runner.run(['create', 'InvalidName']),
        throwsA(
          isA<UsageException>().having(
            (e) => e.message,
            'message',
            contains('Invalid project name'),
          ),
        ),
      );
    });

    test('throws UsageException for too many arguments', () async {
      final command = CreateCommand();
      final runner = CommandRunner<void>('test', 'test runner')
        ..addCommand(command);

      expect(
        () => runner.run(['create', 'valid_name', 'extra']),
        throwsA(
          isA<UsageException>().having(
            (e) => e.message,
            'message',
            contains('Too many arguments'),
          ),
        ),
      );
    });
  });

  group('CreateCommand hooks', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('create_hooks_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    CommandRunner<void> makeRunner({
      required _RecordingHookRunner hookRunner,
      required _RecordingProjectScaffolder scaffolder,
    }) {
      final command = CreateCommand(
        optionsResolver: OptionsResolver(
          workingDirectory: tempDir.path,
          homeDirectory: tempDir.path,
        ),
        scaffolder: scaffolder,
        hookRunner: hookRunner,
        workingDirectory: tempDir.path,
      );
      return CommandRunner<void>('rekeens', 'Rekeens CLI test runner')
        ..addCommand(command);
    }

    void writeCreateHooksConfig() {
      File(p.join(tempDir.path, 'rekeens.yaml')).writeAsStringSync('''
hooks:
  before_create:
    - before_hook
  after_create:
    - after_hook
''');
    }

    test(
      'runs before_create, scaffolding, and after_create in order',
      () async {
        writeCreateHooksConfig();
        final events = <String>[];
        final hookRunner = _RecordingHookRunner(events);
        final scaffolder = _RecordingProjectScaffolder(events);
        final runner = makeRunner(
          hookRunner: hookRunner,
          scaffolder: scaffolder,
        );

        await runner.run(['create', 'my_app', '--platforms=android']);

        expect(events, [
          'hook:before_hook',
          'scaffold:my_app',
          'hook:after_hook',
        ]);

        final expectedParent = p.normalize(p.absolute(tempDir.path));
        expect(hookRunner.workingDirectories, [
          expectedParent,
          p.normalize(p.join(expectedParent, 'my_app')),
        ]);
        expect(hookRunner.projectNames, ['my_app', 'my_app']);
      },
    );

    test('executes hooks in the parent and project directories', () async {
      final beforeCommand = Platform.isWindows
          ? 'echo before> before_marker.txt'
          : 'echo before > before_marker.txt';
      final afterCommand = Platform.isWindows
          ? 'echo after> after_marker.txt'
          : 'echo after > after_marker.txt';
      File(p.join(tempDir.path, 'rekeens.yaml')).writeAsStringSync('''
hooks:
  before_create:
    - "$beforeCommand"
  after_create:
    - "$afterCommand"
''');
      final events = <String>[];
      final projectPath = p.normalize(p.join(tempDir.path, 'my_app'));
      final scaffolder = _RecordingProjectScaffolder(
        events,
        directoryToCreate: projectPath,
      );
      final command = CreateCommand(
        optionsResolver: OptionsResolver(
          workingDirectory: tempDir.path,
          homeDirectory: tempDir.path,
        ),
        scaffolder: scaffolder,
        workingDirectory: tempDir.path,
      );
      final runner = CommandRunner<void>('rekeens', 'Rekeens CLI test runner')
        ..addCommand(command);

      await runner.run(['create', 'my_app', '--platforms=android']);

      expect(
        File(p.join(tempDir.path, 'before_marker.txt')).existsSync(),
        isTrue,
      );
      expect(
        File(p.join(projectPath, 'before_marker.txt')).existsSync(),
        isFalse,
      );
      expect(
        File(p.join(projectPath, 'after_marker.txt')).existsSync(),
        isTrue,
      );
      expect(
        File(p.join(tempDir.path, 'after_marker.txt')).existsSync(),
        isFalse,
      );
    });

    test('--no-hooks skips before_create and after_create', () async {
      writeCreateHooksConfig();
      final events = <String>[];
      final hookRunner = _RecordingHookRunner(events);
      final scaffolder = _RecordingProjectScaffolder(events);
      final runner = makeRunner(hookRunner: hookRunner, scaffolder: scaffolder);

      await runner.run([
        'create',
        'my_app',
        '--platforms=android',
        '--no-hooks',
      ]);

      expect(events, ['scaffold:my_app']);
      expect(hookRunner.runCalls, 0);
    });

    test('failure in before_create aborts before scaffolding', () async {
      writeCreateHooksConfig();
      final events = <String>[];
      final hookRunner = _RecordingHookRunner(events, failOnBeforeCreate: true);
      final scaffolder = _RecordingProjectScaffolder(events);
      final runner = makeRunner(hookRunner: hookRunner, scaffolder: scaffolder);

      await expectLater(
        runner.run(['create', 'my_app', '--platforms=android']),
        throwsA(isA<Exception>()),
      );

      expect(events, ['hook:before_hook']);
      expect(scaffolder.scaffoldCalls, 0);
    });

    test('dry-run passes dryRun to hooks without scaffolding', () async {
      writeCreateHooksConfig();
      final events = <String>[];
      final hookRunner = _RecordingHookRunner(events);
      final scaffolder = _RecordingProjectScaffolder(events);
      final runner = makeRunner(hookRunner: hookRunner, scaffolder: scaffolder);

      await runner.run([
        'create',
        'my_app',
        '--platforms=android',
        '--dry-run',
      ]);

      expect(events, ['hook:before_hook', 'hook:after_hook']);
      expect(hookRunner.dryRunValues, [true, true]);
      expect(scaffolder.scaffoldCalls, 0);
    });
  });
}

class _RecordingHookRunner extends HookRunner {
  _RecordingHookRunner(this.events, {this.failOnBeforeCreate = false});

  final List<String> events;
  final bool failOnBeforeCreate;
  final workingDirectories = <String?>[];
  final projectNames = <String?>[];
  final dryRunValues = <bool>[];
  int runCalls = 0;

  @override
  Future<void> runHooks(List<HookConfig> hooks, HookContext context) async {
    runCalls++;
    workingDirectories.add(context.workingDirectory);
    projectNames.add(context.projectName);
    dryRunValues.add(context.dryRun);

    final hookName = hooks.single.run;
    events.add('hook:$hookName');
    if (failOnBeforeCreate && hookName == 'before_hook') {
      throw Exception('before_create hook failed');
    }
  }
}

class _RecordingProjectScaffolder extends ProjectScaffolder {
  _RecordingProjectScaffolder(this.events, {this.directoryToCreate});

  final List<String> events;
  final String? directoryToCreate;
  int scaffoldCalls = 0;

  @override
  Future<void> scaffold(
    String projectName,
    Map<String, dynamic> options,
  ) async {
    scaffoldCalls++;
    final directory = directoryToCreate;
    if (directory != null) {
      Directory(directory).createSync(recursive: true);
    }
    events.add('scaffold:$projectName');
  }
}
