part of '../../factory_server.dart';

const cliSchema = 'softwarefactory.cli.v1';
const _generators = {
  'model': 'user_profile',
  'provider': 'session',
  'feature': 'login',
  'module': 'order_history',
};

void _validCli(bool ok, [String reason = 'Invalid terminal request.']) {
  if (!ok) throw Denied(400, reason);
}

class CliPolicy {
  CliPolicy([Map<String, String>? environment])
    : env = environment ?? Platform.environment;
  final Map<String, String> env;
  bool write(String? key) =>
      key != null &&
      key.isNotEmpty &&
      (env['FACTORY_CLI_WRITE'] ?? '').split(',').contains(key);
  bool trusted(String? key) =>
      key != null &&
      key.isNotEmpty &&
      (env['FACTORY_CLI_TRUSTED'] ?? '').split(',').contains(key);

  List<String> commands(String? key) => [
    '--version',
    '--help',
    'info',
    'info --format json',
    'config validate',
    'build list',
    'build list --format json',
    'assets list',
    'assets check',
    for (final kind in _generators.entries) ...[
      'generate ${kind.key} ${kind.value} --dry-run',
      if (write(key)) 'generate ${kind.key} ${kind.value}',
    ],
    '$_notesCommand --dry-run',
    if (write(key)) _notesCommand,
    'status --format json',
    'deps list',
    'deps diagnose --dry-run',
    'workspace list --format json',
    'workspace check --changed --dry-run',
    'check --dry-run',
    if (trusted(key)) ...[
      'check',
      'check --profile strict',
      'workspace check --changed',
      'flutter check',
      'dart check',
      'deps get --offline',
    ],
  ];

  List<String> parse(String key, Object? input) {
    _validCli(
      input is String &&
          input.length <= 160 &&
          RegExp(r'^[a-z0-9_ -]+$').hasMatch(input),
      'Use only shared CLI commands.',
    );
    final args = (input as String).trim().split(RegExp(' +'));
    if (args.first == 'cli') args.removeAt(0);
    if (args.firstOrNull == 'generate') {
      _validCli(
        (args.length == 3 || args.length == 4 && args.last == '--dry-run') &&
            _generators.containsKey(args[1]) &&
            args[2].length <= 50 &&
            RegExp(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$').hasMatch(args[2]),
        'Generator or name invalid. Example · cli generate model user_profile',
      );
      _validCli(
        args.length == 4 || write(key),
        'Write access for this project is disabled on the host.',
      );
    } else {
      _validCli(
        commands(key).contains(args.join(' ')) ||
            args.length == 3 &&
                args.first == 'deps' &&
                args[1] == 'why' &&
                RegExp(r'^[a-z][a-z0-9_]{0,62}$').hasMatch(args[2]),
        'Command not in the catalog. Selecting a proposal.',
      );
    }
    return args;
  }
}

String? cliVersion(String text) => RegExp(
  r'^[a-z][a-z0-9_-]{0,31} (\d{1,5}\.\d{1,5}\.\d{1,5}(?:[-+][\w.-]{1,48})?)$',
).firstMatch(text.trim())?[1];
RowData describeCli(List<String> args) {
  String kind(int i) {
    if (i == 2 && args.first == 'generate') return 'snake_case';
    if (i == 2 && args.first == 'deps' && args[1] == 'why') return 'package';
    if (i > 0 && ['--format', '--profile'].contains(args[i - 1])) return 'enum';
    return args[i].startsWith('--') ? 'flag' : 'literal';
  }

  return {
    'arguments': [
      for (final (i, value) in args.indexed) {'value': value, 'kind': kind(i)},
    ],
    'effect': args.contains('--dry-run')
        ? 'dry-run'
        : args.first == 'generate'
        ? 'staged'
        : (args.contains('check') && args.first != 'assets' ||
              args.take(2).join(' ') == 'deps get')
        ? 'toolchain'
        : 'inspect',
  };
}

String cliHint(String state, int? code) => switch (state) {
  'running' => 'Order running.',
  'passed' => 'Order completed.',
  'timeout' => 'Time limit reached. Check runtime and blocking processes.',
  'cancelled' => 'Cancelled. Check checkout for partial changes.',
  'preview' => 'Preview check. Only the confirmation takes over files.',
  'applied' => 'Checking files taken over in the git diff.',
  _ when code == 64 =>
    'Check arguments and select a command from the catalogue.',
  _ when code == null =>
    'Check program file, project access and start conditions.',
  _ => 'Check error output and fix cause before next run.',
};

/// Do not publish partial records. A token can span any number of pipe reads.
class CliOutput {
  CliOutput(this.emit);
  final void Function(String) emit;
  static final _ansi = RegExp(r'\x1b\[[0-?]*[ -/]*[@-~]');
  static final _secret = RegExp(
    r'''(?:authorization|proxy-authorization|cookie|set-cookie|password|passwd|passwort|api[_-]?key|token|secret|private[_-]?key)["']?\s*[:=]'''
    r'|\b(?:bearer|basic)\s+[a-z0-9._+/=-]{5,}|(?:github_pat_|gh[pousr]_|glpat-|sk-)[a-z0-9_-]{8,}'
    r'|\beyJ[\w-]+\.[\w-]+\.[\w-]+|://[^/\s:@]+:[^/\s@]+@',
    caseSensitive: false,
  );
  bool _inside = false;
  _OversizedKeyMarkers? _discard;
  int _bytes = 0;
  final _pending = StringBuffer();
  void add(String block) {
    int start = 0;
    while (start < block.length) {
      final end = block.indexOf('\n', start);
      final chunk = block.substring(start, end < 0 ? null : end);
      _bytes += utf8.encode(chunk).length;
      if (_bytes <= 65536) {
        _pending.write(chunk);
      } else {
        _discard ??= _OversizedKeyMarkers()..add(_pending.toString());
        _pending.clear();
        _discard!.add(chunk);
      }
      if (end < 0) break;
      _row('\n');
      start = end + 1;
    }
  }

  void finish() {
    if (_bytes > 0) _row('');
  }

  void _row(String suffix) {
    final clean = _pending.toString().replaceAll(_ansi, '');
    final markers = _discard?..flush();
    final key = markers?.key ?? clean.contains('PRIVATE KEY-----');
    final start = key && (markers?.begin ?? clean.contains('-----BEGIN '));
    final end = key && (markers?.end ?? clean.contains('-----END '));
    final hidden =
        markers != null || _inside || start || end || _secret.hasMatch(clean);
    _inside = (_inside || start) && !end;
    emit((hidden ? '[redacted]' : clean) + suffix);
    _pending.clear();
    _bytes = 0;
    _discard = null;
  }
}

/// Discard the text of an oversized record but still track PEM boundaries.
/// CSI escapes and markers can cross both pipe reads and the size limit.
final class _OversizedKeyMarkers {
  final _window = StringBuffer();
  bool begin = false, end = false, key = false;
  bool _escape = false, _csi = false;

  void add(String chunk) {
    for (final unit in chunk.codeUnits) {
      if (_csi) {
        if (unit >= 0x20 && unit <= 0x3f) continue;
        _csi = false;
        if (unit >= 0x40 && unit <= 0x7e) continue;
      }
      if (_escape) {
        _escape = false;
        if (unit == 0x5b) {
          _csi = true;
          continue;
        }
      }
      if (unit == 0x1b) {
        _escape = true;
        continue;
      }
      _window.writeCharCode(unit);
      if (_window.length >= 4096) flush();
    }
  }

  void flush() {
    final text = _window.toString();
    begin |= text.contains('-----BEGIN ');
    end |= text.contains('-----END ');
    key |= text.contains('PRIVATE KEY-----');
    // Retain only the overlap required by the longest marker.
    _window
      ..clear()
      ..write(text.substring(max(0, text.length - 15)));
  }
}
