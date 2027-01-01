# Contributing

[English](#english) · [Deutsch](#deutsch)

## English

### Before you start

- Open an [issue](https://github.com/jonasermert/SoftwareFactory/issues/new/choose) first for anything larger than a small fix. Describe the goal, the acceptance criteria and what stays unchanged.
- Report vulnerabilities as described in [SECURITY.md](SECURITY.md), not in an issue.
- Software Factory is written in Dart and Flutter. Please do not add code in other languages.

### Set up

You need Git and Flutter 3.50.4, the version used by the automated checks.

```sh
flutter pub get --enforce-lockfile
```

| Folder | Content |
|---|---|
| `apps/factory_dashboard` | Web dashboard, written with Jaspr |
| `apps/factory_windows` | Windows app with its Flutter UI |
| `packages/factory_server` | Local server and API |
| `packages/factory_cli` | Command line |
| `packages/factory_core`, `packages/factory_quality` | Shared rules and quality checks |
| `tools` | Packaging and repository checks |

### Check your change

Run the checks for the parts you touched:

```sh
dart analyze extensions packages tools/test
dart test tools/test
(cd packages/factory_server && dart test)
(cd apps/factory_dashboard && dart test)
(cd apps/factory_windows && flutter test --no-pub)
```

The README lists [all checks](manual.md#check-the-dart-workspace). If your shell sets `FACTORY_ROOT`, unset it first. Use a disposable profile and never test against your own board data.

### Open a pull request

1. Create a branch from `main` and keep one topic per pull request.
2. Add a test that fails without your change.
3. Update the guide and the [changelog](CHANGELOG.md) when behavior changes. The README needs both its English and its German part.
4. Fill in the pull request template. Say what you did not test.
5. Use invented names and data in tests, screenshots and logs. Commits must not contain keys, private project names or personal paths.

AI assistants are welcome. You remain responsible for the result, so read and test it yourself. Codex contributions carry the trailer from [AGENTS.md](../AGENTS.md).

Unless you state otherwise, your contribution is licensed under the [Apache License 2.0](../LICENSE), like the rest of the project. Name the source and license of any code you did not write.

A maintainer reviews and merges. Green checks alone do not approve a release.

## Deutsch

### Bevor du anfängst

- Lege für alles, was größer als eine kleine Korrektur ist, zuerst ein [Issue](https://github.com/jonasermert/SoftwareFactory/issues/new/choose) an. Beschreibe Ziel, Abnahmekriterien und was unverändert bleibt.
- Melde Sicherheitslücken wie in [SECURITY.md](SECURITY.md) beschrieben, nicht in einem Issue.
- Software Factory ist in Dart und Flutter geschrieben. Bitte ergänze keinen Code in anderen Sprachen.

### Einrichten

Du brauchst Git und Flutter 3.50.4. Diese Version verwenden auch die automatischen Prüfungen.

```sh
flutter pub get --enforce-lockfile
```

| Ordner | Inhalt |
|---|---|
| `apps/factory_dashboard` | Web-Dashboard, mit Jaspr geschrieben |
| `apps/factory_windows` | Windows-App mit ihrer Flutter-Oberfläche |
| `packages/factory_server` | Lokaler Server und API |
| `packages/factory_cli` | Kommandozeile |
| `packages/factory_core`, `packages/factory_quality` | Gemeinsame Regeln und Qualitätsprüfungen |
| `tools` | Pakete bauen und Repository prüfen |

### Änderung prüfen

Führe die Prüfungen für die geänderten Teile aus:

```sh
dart analyze extensions packages tools/test
dart test tools/test
(cd packages/factory_server && dart test)
(cd apps/factory_dashboard && dart test)
(cd apps/factory_windows && flutter test --no-pub)
```

In der README stehen [alle Prüfungen](manual.md#dart-workspace-prüfen). Setzt deine Shell `FACTORY_ROOT`, entferne die Variable vorher. Verwende ein Testprofil und niemals deine eigenen Board-Daten.

### Pull Request öffnen

1. Erstelle einen Branch von `main` und behandle ein Thema pro Pull Request.
2. Ergänze einen Test, der ohne deine Änderung fehlschlägt.
3. Aktualisiere bei geändertem Verhalten die Anleitung und das [Änderungsprotokoll](CHANGELOG.md). In der README gehören der englische und der deutsche Teil dazu.
4. Fülle die Vorlage aus. Schreibe auch, was du nicht getestet hast.
5. Verwende in Tests, Bildern und Protokollen erfundene Namen und Daten. Commits dürfen keine Schlüssel, privaten Projektnamen oder persönlichen Pfade enthalten.

KI-Assistenten sind willkommen. Verantwortlich bleibst du, also lies und teste das Ergebnis selbst. Beiträge von Codex erhalten die Zeile aus [AGENTS.md](../AGENTS.md).

Ohne anderen Hinweis steht dein Beitrag wie das übrige Projekt unter der [Apache-Lizenz 2.0](../LICENSE). Nenne Quelle und Lizenz von Code, den du nicht selbst geschrieben hast.

Ein Betreuer prüft und mergt. Grüne Prüfungen allein sind keine Freigabe für ein Release.
