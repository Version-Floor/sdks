// Package shape check: Dart only, exact runtime dependencies. Exit code 1 on violation.
import 'dart:io';

const _allowed = {'flutter', 'http', 'package_info_plus', 'shared_preferences', 'url_launcher'};
const _platformDirs = ['android', 'ios', 'linux', 'macos', 'windows', 'web'];

void main(List<String>? args) {
  final root = args != null && args.isNotEmpty ? args.first : '.';
  final problems = <String>[];

  for (final dir in _platformDirs) {
    if (Directory('$root/$dir').existsSync()) problems.add('platform folder present: $dir/');
  }

  final lines = File('$root/pubspec.yaml').readAsLinesSync();
  final deps = <String>{};
  var section = '';
  for (final line in lines) {
    if (line.isEmpty || line.startsWith('#')) continue;
    if (!line.startsWith(' ')) {
      section = line.split(':').first;
      continue;
    }
    if (section == 'dependencies' && RegExp(r'^  [A-Za-z_][\w]*:').hasMatch(line)) {
      deps.add(line.trim().split(':').first);
    }
  }
  if (lines.any((l) => l.trim() == 'plugin:')) problems.add('flutter.plugin key present');
  if (!_sameSet(deps, _allowed)) {
    problems.add(
      'runtime dependencies must be exactly ${_allowed.toList()..sort()}, found ${deps.toList()..sort()}',
    );
  }

  if (problems.isEmpty) {
    stdout.writeln('check_package: ok');
    return;
  }
  for (final p in problems) {
    stderr.writeln('check_package: $p');
  }
  exit(1);
}

bool _sameSet(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);
