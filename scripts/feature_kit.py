"""Generate an additive Flutter/Riverpod feature with an explicit GoRouter proposal."""
import argparse
import json
from pathlib import Path
import re
import unicodedata

import yaml


def identifier(term):
    term = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", term).casefold()
    term = term.replace("ä", "ae").replace("ö", "oe").replace("ü", "ue")
    plain = unicodedata.normalize("NFKD", term).encode("ascii","ignore").decode()
    key = re.sub("[^a-z0-9]+", "_", plain).strip("_")
    if not re.fullmatch("[a-z][a-z0-9_]{0,59}", key):
        raise ValueError("The term begins with letters")
    return key


def render(package, term, profile):
    key = identifier(term)
    cls = "".join(word.capitalize() for word in key.split("_"))
    obj = cls[:1].lower() + cls[1:]
    module = {"feature":"features", "module":"modules"}[profile] + "/" + key
    base = f"lib/{module}/"
    root = f"package:{package}/{module}"
    contract = f"""sealed class {cls}Result {{
  const {cls}Result();
}}

final class {cls}Data extends {cls}Result {{
  const {cls}Data(this.items);
  final List<String> items;
}}

final class {cls}Failure extends {cls}Result {{
  const {cls}Failure(this.message);
  final String message;
}}

abstract interface class {cls}Repository {{
  Future<{cls}Result> load();
}}

final class Memory{cls}Repository implements {cls}Repository {{
  const Memory{cls}Repository({{this.items = const [], this.fail = false}});
  final List<String> items;
  final bool fail;

  @override
  Future<{cls}Result> load() async => fail
      ? const {cls}Failure('load_failed')
      : {cls}Data(List<String>.unmodifiable(items));
}}
"""
    page = f"""import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'repository.dart';

final {obj}RepositoryProvider = Provider<{cls}Repository>(
  (ref) => const Memory{cls}Repository(),
);

final {obj}Provider = FutureProvider.autoDispose<List<String>>((ref) async {{
  final result = await ref.watch({obj}RepositoryProvider).load();
  return switch (result) {{
    {cls}Data(:final items) => items,
    {cls}Failure(:final message) => throw StateError(message),
  }};
}});

class {cls}Page extends ConsumerWidget {{
  const {cls}Page({{super.key}});

  @override
  Widget build(BuildContext context, WidgetRef ref) {{
    return Scaffold(
      body: ref.watch({obj}Provider).when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: FilledButton(
            onPressed: () => ref.invalidate({obj}Provider),
            child: const Icon(Icons.refresh),
          ),
        ),
        data: (items) => ListView(
          children: [for (final item in items) ListTile(title: Text(item))],
        ),
      ),
    );
  }}
}}
"""
    tests = f"""import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '{root}/page.dart';
import '{root}/repository.dart';

void main() {{
  for (final fail in [false, true]) {{
    testWidgets('{cls} load failure = $fail', (tester) async {{
      await tester.pumpWidget(ProviderScope(
        overrides: [
          {obj}RepositoryProvider.overrideWithValue(
            Memory{cls}Repository(items: const ['fixture'], fail: fail),
          ),
        ],
        child: const MaterialApp(home: {cls}Page()),
      ));
      await tester.pumpAndSettle();
      expect(fail ? find.byIcon(Icons.refresh) : find.text('fixture'), findsOneWidget);
    }});
  }}
}}
"""
    route = f"import '{root}/page.dart';\n\nGoRoute(path: '/{key.replace('_','-')}', builder: (_, __) => const {cls}Page()),\n"
    keys = [obj + suffix for suffix in ("Title", "Retry", "LoadError")]
    return {base+"repository.dart":contract, base+"page.dart":page,
            f"test/{module}/page_test.dart":tests,
            f"factory/proposals/{key}/route.txt":route,
            f"factory/proposals/{key}/keys.json":json.dumps(keys, indent=2)+"\n"}


def key_conflicts(root, plan):
    proposed = next(path for path in plan if path.endswith("/keys.json"))
    keys = set(json.loads(plan[proposed]))
    paths = [root/"lib/l10n"]
    config = root/"l10n.yaml"
    if config.is_symlink():
        raise ValueError("Linked language configuration")
    if config.is_file():
        options = yaml.safe_load(config.read_text(encoding="utf-8")) or {}
        if not isinstance(options,dict):
            raise ValueError("l10n.yaml check")
        if "arb-dir" in options:
            folder = Path(options["arb-dir"])
            if folder.is_absolute() or ".." in folder.parts:
                raise ValueError("Language folder must be in the package")
            paths = [root / folder]
    proposals = root / "factory/proposals"
    for folder in [*paths, proposals]:
        if folder.resolve() != folder:
            raise ValueError("Linked language folder")
        pattern = "*/keys.json" if folder == proposals else "*.arb"
        for file in sorted(folder.glob(pattern)):
            rel = file.relative_to(root).as_posix()
            if rel == proposed:
                continue
            if file.resolve()!=file or not file.is_file() or file.stat().st_size>4194304:
                raise ValueError("Check the language file")
            data = json.loads(file.read_text(encoding="utf-8"))
            if not isinstance(data, list if folder==proposals else dict):
                raise ValueError("Invalid language format")
            if keys.intersection(data):
                yield rel


def generate(root, term, profile="feature", apply=False):
    root = root.resolve(strict=True)
    spec = root / "pubspec.yaml"
    if spec.is_symlink() or spec.stat().st_size > 262144:
        raise ValueError("Checking the manifest")
    package = yaml.safe_load(spec.read_text(encoding="utf-8"))["name"]
    if not re.fullmatch("[a-z][a-z0-9_]*", package):
        raise ValueError("Checking the package name")
    plan = render(package, term, profile)
    conflicts, pending = [], []
    for path, content in plan.items():
        dest = root / path
        # A file in place of a directory must block the whole preview before
        # any outputs are created, even if the conflicting path is last.
        parents = dest.relative_to(root).parents
        if (dest.resolve() != dest or dest.is_symlink()
                or any((root / p).exists() and not (root / p).is_dir() for p in parents)):
            conflicts.append(path)
        elif dest.exists():
            if not dest.is_file() or dest.read_bytes() != content.encode():
                conflicts.append(path)
        else:
            pending.append(path)
    if not conflicts:
        conflicts.extend(key_conflicts(root,plan))
    if apply and not conflicts:
        for path in pending:
            dest = root / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            with dest.open("xb") as f:
                f.write(plan[path].encode())
    return dict(pending=pending, conflicts=conflicts, written=pending if apply and not conflicts else [])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    parser.add_argument("term")
    parser.add_argument("--profile", choices=["feature","module"], default="feature")
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    try:
        result = generate(args.project, args.term, args.profile, args.apply)
    except (OSError, RuntimeError, TypeError, KeyError, ValueError, yaml.YAMLError) as exc:
        parser.error(str(exc))
    print(json.dumps(result, indent=2))
    return int(bool(result["conflicts"]))


if __name__ == "__main__":
    raise SystemExit(main())
