import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rekeens_flutter_cli/utils/logger.dart';
import 'package:rekeens_flutter_cli/utils/project_paths.dart';

typedef _TemplateResolutionKey = ({
  String category,
  String? subPath,
  String workingDirectory,
  String? packageRootOverride,
  String? homeDirectory,
});

class TemplateResolver {
  const TemplateResolver({this.homeDirectoryOverride});

  final String? homeDirectoryOverride;

  static final Map<_TemplateResolutionKey, String> _cache = {};

  static void clearCache() {
    _cache.clear();
  }

  Future<String> resolve({
    required String category,
    String? subPath,
    String? workingDirectory,
    String? packageRootOverride,
  }) async {
    final segments = <String>[category, ?subPath];
    final home = homeDirectoryOverride ?? _homeDirectory();
    final cwd = workingDirectory ?? Directory.current.path;
    final cacheKey = (
      category: category,
      subPath: subPath,
      workingDirectory: cwd,
      packageRootOverride: packageRootOverride,
      homeDirectory: home,
    );

    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final candidates = <String>[];

    if (home != null) {
      candidates.add(p.joinAll([home, '.rekeens', 'templates', ...segments]));
    }

    candidates.add(p.joinAll([cwd, '.rekeens', 'templates', ...segments]));

    String? root;
    try {
      root = packageRootOverride ?? await getPackageRoot();
    } catch (e) {
      logger.warn('Could not resolve package root: $e');
      root = null;
    }
    if (root != null) {
      candidates.add(p.joinAll([root, 'templates', ...segments]));
    }

    for (final candidate in candidates) {
      if (Directory(candidate).existsSync()) {
        _cache[cacheKey] = candidate;
        return candidate;
      }
    }

    final location = subPath == null ? category : '$category/$subPath';
    throw StateError(
      'Template "$location" not found. Searched:\n'
      '${candidates.map((c) => '  - $c').join('\n')}',
    );
  }

  String? _homeDirectory() {
    final env = Platform.environment;
    return env['HOME'] ?? env['USERPROFILE'];
  }
}
