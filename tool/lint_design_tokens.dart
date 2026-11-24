import 'dart:io';

/// CI gate enforcing design token discipline in `lib/src/app` and `lib/src/features`.
///
/// Rules:
/// 1. Forbid raw `Color(0x...)` literals unless annotated with `// dart-define-allow-color`.
/// 2. Forbid raw numeric `BorderRadius.circular(<n>)` / `Radius.circular(<n>)`
///    outside the approved widget micro/exception set `{2, 3, 4, 5.5, 22, 99}`.
/// 3. Forbid raw numeric `sigmaX:` / `sigmaY:` literals inside `ImageFilter.blur(...)`
///    unless annotated with `// dart-define-allow-blur`.
void main(List<String> args) {
  final root = Directory.current.path;
  final scanRoots = args.isNotEmpty
      ? args
      : const ['lib/src/app', 'lib/src/features'];

  final violations = lintDesignTokenDirectories(root, scanRoots);
  if (violations.isNotEmpty) {
    for (final v in violations) {
      stderr.writeln(v);
    }
    stderr.writeln(
      'Found ${violations.length} design token violation(s). '
      'Use AppColors / AppRadius / AppGlass tokens or document a whitelist comment.',
    );
    exitCode = 1;
    return;
  }

  stdout.writeln('Design token lint passed.');
}

final Set<double> approvedRadiusExceptions = {2, 3, 4, 5.5, 22, 99};

const Set<String> _tokenSourceWhitelist = {
  'lib/src/core/presentation/app_theme.dart',
  'lib/src/core/presentation/app_glass.dart',
};

final _colorLiteralPattern = RegExp(r'Color\s*\(\s*0x[0-9a-fA-F]+');
final _radiusLiteralPattern = RegExp(
  r'(?:BorderRadius|Radius)\.circular\(\s*([0-9]+(?:\.[0-9]+)?)\s*\)',
);
final _blurCallPattern = RegExp(r'ImageFilter\.blur\s*\(');
final _sigmaLiteralPattern = RegExp(r'sigma[XY]\s*:\s*([0-9]+(?:\.[0-9]+)?)\b');

List<String> lintDesignTokenDirectories(
  String repoRoot,
  List<String> relativeDirs,
) {
  final violations = <String>[];
  final rootNormalized = repoRoot.replaceAll('\\', '/');

  for (final dirRel in relativeDirs) {
    final candidateDir = Directory(dirRel);
    final dir = candidateDir.isAbsolute
        ? candidateDir
        : Directory('$repoRoot${Platform.pathSeparator}$dirRel');
    if (!dir.existsSync()) continue;

    final files =
        dir
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    for (final file in files) {
      final normPath = file.path.replaceAll('\\', '/');
      final relPath = normPath.startsWith('$rootNormalized/')
          ? normPath.substring(rootNormalized.length + 1)
          : normPath;
      if (_tokenSourceWhitelist.contains(relPath)) continue;

      final lines = file.readAsLinesSync();
      violations.addAll(lintDesignTokensInLines(relPath, lines));
    }
  }

  return violations;
}

List<String> lintDesignTokensInLines(String relPath, List<String> lines) {
  final violations = <String>[];

  bool hasAllowComment(int lineIndex, String marker) {
    if (lines[lineIndex].contains(marker)) return true;
    if (lineIndex > 0 && lines[lineIndex - 1].contains(marker)) return true;
    return false;
  }

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trimLeft();
    if (trimmed.startsWith('//')) continue;

    // 1. Raw Color(0x...) literals
    if (_colorLiteralPattern.hasMatch(line) &&
        !hasAllowComment(i, 'dart-define-allow-color')) {
      violations.add(
        '$relPath:${i + 1}: [color] Raw Color(0x...) literal is forbidden; '
        'use AppColors token or // dart-define-allow-color: <reason>.',
      );
    }

    // 2. Raw BorderRadius.circular(<n>) / Radius.circular(<n>) outside whitelist
    for (final match in _radiusLiteralPattern.allMatches(line)) {
      final parsed = double.tryParse(match.group(1)!);
      if (parsed != null &&
          !approvedRadiusExceptions.contains(parsed) &&
          !hasAllowComment(i, 'dart-define-allow-radius')) {
        violations.add(
          '$relPath:${i + 1}: [radius] Non-token radius ${match.group(1)}; '
          'use AppRadius hierarchy tokens instead.',
        );
      }
    }

    // 3. Raw numeric sigmaX/sigmaY inside ImageFilter.blur(...)
    if (_blurCallPattern.hasMatch(line)) {
      final windowEnd = (i + 5).clamp(0, lines.length);
      var blockAllowed = hasAllowComment(i, 'dart-define-allow-blur');
      for (var j = i; j < windowEnd; j++) {
        final candidate = lines[j];
        if (candidate.contains('dart-define-allow-blur')) {
          blockAllowed = true;
        }
        if (candidate.trimLeft().startsWith('//')) continue;
        final sigmaMatch = _sigmaLiteralPattern.firstMatch(candidate);
        if (sigmaMatch != null && !blockAllowed) {
          violations.add(
            '$relPath:${j + 1}: [blur] Raw blur sigma ${sigmaMatch.group(1)} '
            'inside ImageFilter.blur; use AppGlass.blur* token.',
          );
          break;
        }
        if (j > i && candidate.contains(')')) break;
      }
    }
  }

  return violations;
}
