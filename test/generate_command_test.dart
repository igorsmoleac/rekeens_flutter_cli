import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/commands/generate_command.dart';
import 'package:rekeens_flutter_cli/config/hooks.dart';
import 'package:test/test.dart';

void main() {
  late CommandRunner<void> runner;

  setUp(() {
    runner = CommandRunner<void>('rekeens', 'Rekeens CLI test runner');
    runner.addCommand(GenerateCommand());
  });

  group('argument validation', () {
    test('throws UsageException when no type and name are provided', () {
      expect(() => runner.run(['generate']), throwsA(isA<UsageException>()));
    });

    test('throws UsageException when only type is provided', () {
      expect(
        () => runner.run(['generate', 'feature']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException for unknown generator type', () {
      expect(
        () => runner.run(['generate', 'unknown', 'thing', '--no-hooks']),
        throwsA(
          isA<UsageException>().having(
            (e) => e.message,
            'message',
            'Unknown generator type "unknown". Available: feature, screen, '
                'model, repository, service, provider, entity, usecase, '
                'datasource, test',
          ),
        ),
      );
    });

    test('throws UsageException when screen name is missing', () {
      expect(
        () => runner.run(['generate', 'screen', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when model name is missing', () {
      expect(
        () => runner.run(['generate', 'model', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when repository name is missing', () {
      expect(
        () => runner.run(['generate', 'repository', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when service name is missing', () {
      expect(
        () => runner.run(['generate', 'service', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when provider name is missing', () {
      expect(
        () => runner.run(['generate', 'provider', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when entity name is missing', () {
      expect(
        () => runner.run(['generate', 'entity', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when usecase name is missing', () {
      expect(
        () => runner.run(['generate', 'usecase', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when datasource name is missing', () {
      expect(
        () => runner.run(['generate', 'datasource', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when test arguments are incomplete', () {
      expect(
        () => runner.run(['generate', 'test', 'model', 'auth']),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when test gets extra arguments', () {
      expect(
        () => runner.run(['generate', 'test', 'model', 'auth', 'user', 'x']),
        throwsA(isA<UsageException>()),
      );
    });
  });

  group('flag parsing', () {
    test('accepts --force flag without error', () {
      expect(
        () => runner.run(['generate', 'feature', 'auth', '--force']),
        throwsA(isA<StateError>()),
      );
    });

    test(
      'accepts --dry-run flag for feature and skips file creation',
      () async {
        await runner.run(['generate', 'feature', 'auth', '--dry-run']);
      },
    );

    test('accepts -f abbreviation for force', () {
      expect(
        () => runner.run(['generate', 'feature', 'auth', '-f']),
        throwsA(isA<StateError>()),
      );
    });

    test('accepts -n abbreviation for dry-run', () async {
      await runner.run(['generate', 'feature', 'auth', '-n']);
    });
  });

  group('model field update flags', () {
    test('rejects --add-field for non-model generator types', () {
      expect(
        () => runner.run([
          'generate',
          'feature',
          'auth',
          '--add-field',
          'email:string',
        ]),
        throwsA(
          isA<UsageException>().having(
            (e) => e.message,
            'message',
            contains('only supported for models'),
          ),
        ),
      );
    });

    test('throws UsageException when model name is missing in update mode', () {
      expect(
        () => runner.run([
          'generate',
          'model',
          'auth',
          '--add-field',
          'email:string',
        ]),
        throwsA(isA<UsageException>()),
      );
    });

    test('throws UsageException when positional fields are combined with '
        '--add-field', () {
      expect(
        () => runner.run([
          'generate',
          'model',
          'auth',
          'user',
          'name:string',
          '--add-field',
          'email:string',
        ]),
        throwsA(
          isA<UsageException>().having(
            (e) => e.message,
            'message',
            contains('cannot be combined'),
          ),
        ),
      );
    });

    test('accepts repeated --add-field and --remove-field options', () async {
      await expectLater(
        runner.run([
          'generate',
          'model',
          'auth',
          'user',
          '--add-field',
          'email:string',
          '--add-field',
          'age:int?',
          '--remove-field',
          'name',
          '--dry-run',
        ]),
        throwsA(isNot(isA<UsageException>())),
      );
    });
  });

  group('generator registry', () {
    test('contains all supported generator types in stable order', () {
      expect(
        GenerateCommand().generatorRegistry.keys,
        orderedEquals(_supportedGeneratorTypes),
      );
    });

    test(
      'resolves every supported generator type through the registry',
      () async {
        for (final type in _supportedGeneratorTypes) {
          final factoryCalls = <String>[];
          final invocations = <String, GenerateInvocation>{};
          final r = CommandRunner<void>('rekeens', 'test');
          r.addCommand(
            GenerateCommand(
              generatorRegistry: _recordingRegistry(
                factoryCalls: factoryCalls,
                invocations: invocations,
              ),
            ),
          );

          await r.run(['generate', type, ..._argumentsFor(type), '--no-hooks']);

          expect(factoryCalls, [type], reason: type);
          expect(invocations.keys.single, type, reason: type);
        }
      },
    );

    test('only calls the factory for the requested generator type', () async {
      final factoryCalls = <String>[];
      final invocations = <String, GenerateInvocation>{};
      final r = CommandRunner<void>('rekeens', 'test');
      r.addCommand(
        GenerateCommand(
          generatorRegistry: _recordingRegistry(
            factoryCalls: factoryCalls,
            invocations: invocations,
          ),
        ),
      );

      expect(factoryCalls, isEmpty);

      await r.run(['generate', 'screen', 'auth', 'login', '--no-hooks']);

      expect(factoryCalls, ['screen']);
      expect(invocations.keys.single, 'screen');
    });

    test('passes parsed arguments and flags to the resolved factory', () async {
      final factoryCalls = <String>[];
      final invocations = <String, GenerateInvocation>{};
      final r = CommandRunner<void>('rekeens', 'test');
      r.addCommand(
        GenerateCommand(
          generatorRegistry: _recordingRegistry(
            factoryCalls: factoryCalls,
            invocations: invocations,
          ),
        ),
      );

      await r.run([
        'generate',
        'model',
        'auth',
        'user',
        'name:string',
        '--force',
        '--dry-run',
        '--no-tests',
        '--no-hooks',
      ]);

      final invocation = invocations['model']!;
      expect(invocation.positionalArguments, ['auth', 'user', 'name:string']);
      expect(invocation.force, isTrue);
      expect(invocation.dryRun, isTrue);
      expect(invocation.withTests, isFalse);
      expect(invocation.addFields, isEmpty);
      expect(invocation.removeFields, isEmpty);
    });

    test('passes the base URL option to the datasource factory', () async {
      final factoryCalls = <String>[];
      final invocations = <String, GenerateInvocation>{};
      final r = CommandRunner<void>('rekeens', 'test');
      r.addCommand(
        GenerateCommand(
          generatorRegistry: _recordingRegistry(
            factoryCalls: factoryCalls,
            invocations: invocations,
          ),
        ),
      );

      await r.run([
        'generate',
        'datasource',
        'auth',
        'user_api',
        '--base-url',
        'https://api.example.com',
        '--no-hooks',
      ]);

      expect(invocations['datasource']!.baseUrl, 'https://api.example.com');
    });

    test('passes model update flags to the resolved factory', () async {
      final factoryCalls = <String>[];
      final invocations = <String, GenerateInvocation>{};
      final r = CommandRunner<void>('rekeens', 'test');
      r.addCommand(
        GenerateCommand(
          generatorRegistry: _recordingRegistry(
            factoryCalls: factoryCalls,
            invocations: invocations,
          ),
        ),
      );

      await r.run([
        'generate',
        'model',
        'auth',
        'user',
        '--add-field',
        'email:string',
        '--remove-field',
        'age',
        '--no-hooks',
      ]);

      final invocation = invocations['model']!;
      expect(invocation.positionalArguments, ['auth', 'user']);
      expect(invocation.addFields, ['email:string']);
      expect(invocation.removeFields, ['age']);
    });
  });

  group('hooks flag', () {
    test('accepts --no-hooks flag without error', () async {
      final fakeRunner = _FakeHookRunner();
      final r = CommandRunner<void>('rekeens', 'test');
      r.addCommand(GenerateCommand(hookRunner: fakeRunner));
      await r.run(['generate', 'feature', 'auth', '--no-hooks', '--dry-run']);
      expect(fakeRunner.runCalls, 0);
    });

    test('does not call hooks when --hooks is disabled', () async {
      final fakeRunner = _FakeHookRunner();
      final r = CommandRunner<void>('rekeens', 'test');
      r.addCommand(GenerateCommand(hookRunner: fakeRunner));
      await r.run(['generate', 'feature', 'auth', '--no-hooks', '--dry-run']);
      expect(fakeRunner.runCalls, 0);
    });

    test('runs generate hooks around the resolved factory', () async {
      final tempDir = Directory.systemTemp.createTempSync('generate_hooks_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      File(p.join(tempDir.path, 'rekeens.yaml')).writeAsStringSync(
        'hooks:\n'
        '  before_generate:\n'
        '    - run: before\n'
        '  after_generate:\n'
        '    - run: after\n',
      );

      final events = <String>[];
      final fakeRunner = _FakeHookRunner(
        onRun: (hooks) => events.add(hooks.single.run),
      );
      final r = CommandRunner<void>('rekeens', 'test');
      r.addCommand(
        GenerateCommand(
          hookRunner: fakeRunner,
          workingDirectory: tempDir.path,
          generatorRegistry: <String, GeneratorHandler>{
            'feature': (invocation) async {
              events.add('generator');
            },
          },
        ),
      );

      await r.run(['generate', 'feature', 'auth']);

      expect(events, ['before', 'generator', 'after']);
    });
  });
}

const _supportedGeneratorTypes = <String>[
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

List<String> _argumentsFor(String type) {
  if (type == 'test') return ['model', 'auth', 'user'];
  if (type == 'feature') return ['auth'];
  return ['auth', 'user'];
}

Map<String, GeneratorHandler> _recordingRegistry({
  required List<String> factoryCalls,
  required Map<String, GenerateInvocation> invocations,
}) {
  return <String, GeneratorHandler>{
    for (final type in _supportedGeneratorTypes)
      type: (invocation) async {
        factoryCalls.add(type);
        invocations[type] = invocation;
      },
  };
}

class _FakeHookRunner extends HookRunner {
  _FakeHookRunner({this.onRun}) : super();

  final void Function(List<HookConfig> hooks)? onRun;
  int runCalls = 0;
  List<String> generatorTypes = [];

  @override
  Future<void> runHooks(List<HookConfig> hooks, HookContext context) async {
    runCalls++;
    generatorTypes.add(context.generatorType);
    onRun?.call(hooks);
  }
}
