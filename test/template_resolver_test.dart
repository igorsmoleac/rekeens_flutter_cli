import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/utils/template_resolver.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempRoot;
  late Directory fakePackageRoot;
  late Directory workingDir;
  late Directory fakeHome;

  setUp(() {
    TemplateResolver.clearCache();
    tempRoot = Directory.systemTemp.createTempSync('tpl_resolver_test_');
    fakePackageRoot = Directory(p.join(tempRoot.path, 'pkg'))..createSync();
    workingDir = Directory(p.join(tempRoot.path, 'project'))..createSync();
    fakeHome = Directory(p.join(tempRoot.path, 'home'))..createSync();
  });

  tearDown(() {
    TemplateResolver.clearCache();
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
  });

  Directory builtInIn(Directory packageRoot, String category, [String? sub]) {
    final dir = Directory(
      p.joinAll([packageRoot.path, 'templates', category, ?sub]),
    )..createSync(recursive: true);
    File(p.join(dir.path, 'built_in.txt')).writeAsStringSync('builtin');
    return dir;
  }

  Directory builtIn(String category, [String? sub]) {
    return builtInIn(fakePackageRoot, category, sub);
  }

  Directory localIn(Directory projectDir, String category, [String? sub]) {
    final dir = Directory(
      p.joinAll([projectDir.path, '.rekeens', 'templates', category, ?sub]),
    )..createSync(recursive: true);
    File(p.join(dir.path, 'local.txt')).writeAsStringSync('local');
    return dir;
  }

  Directory local(String category, [String? sub]) {
    return localIn(workingDir, category, sub);
  }

  Directory homeIn(Directory homeDir, String category, [String? sub]) {
    final dir = Directory(
      p.joinAll([homeDir.path, '.rekeens', 'templates', category, ?sub]),
    )..createSync(recursive: true);
    File(p.join(dir.path, 'home.txt')).writeAsStringSync('home');
    return dir;
  }

  Directory home(String category, [String? sub]) {
    return homeIn(fakeHome, category, sub);
  }

  test(
    'falls back to built-in templates when no user/local templates exist',
    () async {
      final b = builtIn('features', 'feature');
      final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

      final resolved = await resolver.resolve(
        category: 'features',
        subPath: 'feature',
        workingDirectory: workingDir.path,
        packageRootOverride: fakePackageRoot.path,
      );

      expect(resolved, b.path);
      expect(File(p.join(resolved, 'built_in.txt')).existsSync(), isTrue);
    },
  );

  test('prefers local project templates over built-in', () async {
    builtIn('features', 'feature');
    final l = local('features', 'feature');
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    final resolved = await resolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );

    expect(resolved, l.path);
    expect(File(p.join(resolved, 'local.txt')).existsSync(), isTrue);
    expect(File(p.join(resolved, 'built_in.txt')).existsSync(), isFalse);
  });

  test('prefers home templates over local and built-in', () async {
    final h = home('features', 'feature');
    local('features', 'feature');
    builtIn('features', 'feature');
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    final resolved = await resolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );

    expect(resolved, h.path);
    expect(File(p.join(resolved, 'home.txt')).existsSync(), isTrue);
    expect(File(p.join(resolved, 'local.txt')).existsSync(), isFalse);
    expect(File(p.join(resolved, 'built_in.txt')).existsSync(), isFalse);
  });

  test('throws StateError when template not found anywhere', () async {
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    expect(
      () => resolver.resolve(
        category: 'features',
        subPath: 'missing',
        workingDirectory: workingDir.path,
        packageRootOverride: fakePackageRoot.path,
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('resolves base category without subPath', () async {
    final b = builtIn('base');
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    final resolved = await resolver.resolve(
      category: 'base',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );

    expect(resolved, b.path);
  });

  test('returns the cached result on repeated lookups', () async {
    final b = builtIn('features', 'feature');
    final l = local('features', 'feature');
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    Future<String> resolve() {
      return resolver.resolve(
        category: 'features',
        subPath: 'feature',
        workingDirectory: workingDir.path,
        packageRootOverride: fakePackageRoot.path,
      );
    }

    final first = await resolve();
    expect(first, l.path);

    l.deleteSync(recursive: true);

    final second = await resolve();
    expect(second, first);

    TemplateResolver.clearCache();
    final afterClear = await resolve();
    expect(afterClear, b.path);
  });

  test('clearCache picks up newly added overrides', () async {
    final b = builtIn('features', 'feature');
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    Future<String> resolve() {
      return resolver.resolve(
        category: 'features',
        subPath: 'feature',
        workingDirectory: workingDir.path,
        packageRootOverride: fakePackageRoot.path,
      );
    }

    final initial = await resolve();
    expect(initial, b.path);

    final h = home('features', 'feature');
    expect(await resolve(), b.path);

    TemplateResolver.clearCache();
    expect(await resolve(), h.path);
  });

  test('cache entries for different project paths do not collide', () async {
    final firstLocal = local('features', 'feature');
    final otherWorkingDir = Directory(p.join(tempRoot.path, 'other_project'))
      ..createSync();
    final otherLocal = localIn(otherWorkingDir, 'features', 'feature');
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    final first = await resolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );
    final second = await resolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: otherWorkingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );

    expect(first, firstLocal.path);
    expect(second, otherLocal.path);
  });

  test('cache entries for different home directories do not collide', () async {
    final firstHome = home('features', 'feature');
    final otherHomeDir = Directory(p.join(tempRoot.path, 'other_home'))
      ..createSync();
    final otherHome = homeIn(otherHomeDir, 'features', 'feature');
    final firstResolver = TemplateResolver(
      homeDirectoryOverride: fakeHome.path,
    );
    final otherResolver = TemplateResolver(
      homeDirectoryOverride: otherHomeDir.path,
    );

    final first = await firstResolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );
    final second = await otherResolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );

    expect(first, firstHome.path);
    expect(second, otherHome.path);
  });

  test('cache entries for different template paths do not collide', () async {
    final feature = local('features', 'feature');
    final otherFeature = local('features', 'other');
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    final first = await resolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );
    final second = await resolver.resolve(
      category: 'features',
      subPath: 'other',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );

    expect(first, feature.path);
    expect(second, otherFeature.path);
  });

  test('cache entries for different package roots do not collide', () async {
    final firstBuiltIn = builtIn('features', 'feature');
    final otherPackageRoot = Directory(p.join(tempRoot.path, 'other_pkg'))
      ..createSync();
    final otherBuiltIn = builtInIn(otherPackageRoot, 'features', 'feature');
    final resolver = TemplateResolver(homeDirectoryOverride: fakeHome.path);

    final first = await resolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: workingDir.path,
      packageRootOverride: fakePackageRoot.path,
    );
    final second = await resolver.resolve(
      category: 'features',
      subPath: 'feature',
      workingDirectory: workingDir.path,
      packageRootOverride: otherPackageRoot.path,
    );

    expect(first, firstBuiltIn.path);
    expect(second, otherBuiltIn.path);
  });
}
