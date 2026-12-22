import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/config/config_loader.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late Directory fakeHome;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('project_config_test_');
    fakeHome = Directory.systemTemp.createTempSync('project_config_home_');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    if (fakeHome.existsSync()) fakeHome.deleteSync(recursive: true);
  });

  group('ConfigLoader.loadProjectDefaults', () {
    test('loads defaults only from the target project directory', () {
      File(p.join(tempDir.path, 'rekeens.yaml')).writeAsStringSync('''
defaults:
  state_management: bloc
  router: none
''');

      final result = ConfigLoader.loadProjectDefaults(
        workingDirectory: tempDir.path,
      );

      expect(result['state_management'], 'bloc');
      expect(result['router'], 'none');
    });

    test('does not fall back to a home rekeens.yaml', () {
      File(p.join(fakeHome.path, 'rekeens.yaml')).writeAsStringSync('''
defaults:
  state_management: bloc
''');

      expect(
        () => ConfigLoader.loadProjectDefaults(workingDirectory: tempDir.path),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('rekeens.yaml not found'),
          ),
        ),
      );
    });

    test('throws when the defaults section is missing', () {
      File(
        p.join(tempDir.path, 'rekeens.yaml'),
      ).writeAsStringSync('other: value\n');

      expect(
        () => ConfigLoader.loadProjectDefaults(workingDirectory: tempDir.path),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('must contain a "defaults" section'),
          ),
        ),
      );
    });
  });
}
