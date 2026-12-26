"""Read-only interpretation of the retained, redacted Flutter console."""
from pathlib import Path
import re
from urllib.parse import unquote

from scripts.github_api import Problem

RULES = (
    (r"overflowed by|renderflex|renderbox was not laid", "Layout",
     "Check the size limits of the widget and test it with narrow window width."),
    (r"timeout|timed out|pumpandsettle timed", "Time-out",
     "Check open futures, timers and ongoing animations before the next pumpAndSettle."),
    (r"null check operator|type 'null'|unexpected null", "Zero value",
     "Check when the value is initialized and which case the test data covers."),
    (r"couldn't resolve|target of uri|uri_does_not_exist|version solving failed|package_config",
     "Dependency", "Check import and pubspec.yaml. Update dependencies with flutter pub get as needed."),
    (r"expected:|testfailure|failed assertion|does not match", "Expectations injured",
     "Compare Shall and Is. Check the test data first, and then the calculation in the application code."),
    (r"error:|compilation failed|undefined_|syntax", "Compilation",
     "Fix the first error and rerun flutter analyze."),
)
HEADER = re.compile(r"^\d+:\d+(?::\d+)? [+]\d+(?: [~-]\d+)*: (.{1,1500}) \[E\]$", re.M)
LOCATION = re.compile(r"(?:^|[ (])((?:test|integration_test|lib)/[\w ./+-]{1,400}?\.dart)(?::| +)(\d{1,7})(?::(\d{1,7}))?\b")


def valid(path):
    return (re.fullmatch(r"(?:lib|test|integration_test)/[\w ./+-]{1,400}\.dart", path)
            and all(part and not part.endswith(('.', ' ')) for part in path.split('/')))


def source(directory, relative):
    root = Path(directory).resolve()
    if not valid(relative):
        raise Problem("changed")
    file = (root / relative).resolve()
    if not file.is_relative_to(root) or not file.is_file() or file.suffix != '.dart' or file != root / relative:
        raise Problem("changed")
    return file


def arguments(target):
    # Escape only Dart RegExp metacharacters, including those in group names.
    pattern = re.sub(r'([\\.^$|?*+()\[\]{}])', r'\\\1', target['name'])
    return ['--name=^' + pattern + '$', target['file']]


def parse(row, output, package):
    if row.get("status") not in ('failed', 'timeout', 'error') or row['mode'] not in ('test', 'analyze'):
        return []
    root = row['directory'].replace('\\', '/').rstrip('/') + '/'
    def local(line):
        line = line.replace('\\', '/')
        if 'file:///' in line:
            line = unquote(line).replace('file:///' if ':' in root else 'file://', '')
        return line.replace(root, '').replace(f'package:{package}/', 'lib/')

    headers = list(HEADER.finditer(output)) if row['mode'] == 'test' else []
    blocks = []
    for i, match in enumerate(headers):
        end = headers[i+1].start() if i+1 < len(headers) else len(output)
        blocks.append((match[1], output[match.end():end].split('\nFailing tests:')[0]))
    if row['mode'] == 'analyze':
        blocks = [('', line) for line in output.splitlines()
                  if re.match(r'^\s*(error|warning|info)\s+[-•]', line, re.I)]
    findings = []
    for title, block in (blocks or [('', output)])[:30]:
        locations = []
        for line in block.splitlines():
            for match in LOCATION.finditer(local(line)):
                point = dict(file=match[1], line=int(match[2]), column=int(match[3] or 1))
                if valid(match[1]) and point['line'] and point['column'] and point not in locations:
                    locations.append(point)
            if len(locations) >= 5:
                break
        default = ('Dart analysis', 'Check the diagnostic code and location with flutter analyze.') if row['mode']=='analyze' else (
            'Cause open', 'Check the first error message in the log and the local Flutter installation.')
        text = 'timeout' if row['status'] == 'timeout' else block
        category, hint = next(((c, h) for pattern, c, h in RULES if re.search(pattern, text, re.I)), default)
        file = None
        if title:
            prefix, sep, name = title.partition('_test.dart: ')
            if sep:
                file = local(prefix + '_test.dart')
                title = name
            else:
                tests = {p['file'] for p in locations if p['file'].endswith('_test.dart')}
                if len(tests) == 1:
                    file = tests.pop()
        item = dict(category=category, hint=hint, locations=locations[:5], title=title or block.strip().split('\n')[0][:200])
        if (file and valid(file) and file.startswith('test/') and title.isprintable()
                and 0 < len(title) <= 500 and '***' not in title and not title.startswith('loading ')):
            item['target'] = dict(file=file, name=title)
        findings.append(item)
    return findings


def diagnosis(history, selected, output, package):
    if output is None:
        return None
    for i, row in enumerate(history):
        if selected and row['id'] != selected:
            continue
        findings = parse(row, output, package)
        if not findings:
            return None
        result = dict(id=row['id'], findings=findings)
        for old in history[i+1:]:
            if (old['status'] == 'passed' and old['mode'] == row['mode']
                    and old.get('target') == row.get('target') and old['directory'] == row['directory']):
                result['baseline'] = dict(id=old['id'], commit=old['commit'], branch=old['branch'],
                                          changes=old['changes'], seconds=old['seconds'],
                                          delta=round(row['seconds'] - old['seconds'], 2))
                break
        return result
