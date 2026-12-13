// Fails when the line coverage in `coverage/lcov.info` is below the threshold.
//
// Usage:
//   fvm flutter test --coverage
//   fvm dart run tool/check_coverage.dart [minPercent]

import 'dart:io';

const double defaultThreshold = 75;

void main(List<String> args) {
  final threshold = args.isEmpty
      ? defaultThreshold
      : double.tryParse(args.first) ?? defaultThreshold;

  final file = File('coverage/lcov.info');
  if (!file.existsSync()) {
    stderr.writeln(
      'coverage/lcov.info not found — run `fvm flutter test --coverage` first.',
    );
    exitCode = 1;
    return;
  }

  var found = 0;
  var hit = 0;
  for (final line in file.readAsLinesSync()) {
    if (line.startsWith('LF:')) found += int.parse(line.substring(3));
    if (line.startsWith('LH:')) hit += int.parse(line.substring(3));
  }

  final percent = found == 0 ? 0.0 : hit * 100 / found;
  stdout.writeln(
    'Line coverage: ${percent.toStringAsFixed(1)}% '
    '($hit/$found), threshold: ${threshold.toStringAsFixed(1)}%',
  );

  if (percent < threshold) {
    stderr.writeln('Coverage is below the threshold.');
    exitCode = 1;
  }
}
