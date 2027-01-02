# Software Factory

<!-- ALL-CONTRIBUTORS-BADGE:START - Do not remove or modify this section -->
[![All Contributors](https://img.shields.io/badge/all_contributors-2-orange.svg?style=flat-square)](#contributors-)
<!-- ALL-CONTRIBUTORS-BADGE:END -->

[English](#english) · [Deutsch](#deutsch) · [Guides](docs/README.md) · [Releases](https://github.com/jonasermert/SoftwareFactory/releases)

## English

Software Factory is a local dashboard for Flutter projects. Turn a GitHub issue into a work order, run checks and review the results against the exact commit you plan to ship. You decide what gets merged.

## Quick start

With Docker Compose v2, follow the [ready-made package guide](docs/manual.md#ready-made-docker-package). To build from source on Linux or macOS, install Git, Flutter 3.50.4 and Dart 3.14.4.

```sh
git clone https://github.com/jonasermert/SoftwareFactory.git
cd SoftwareFactory
flutter pub get --enforce-lockfile
dart run packages/factory_cli/bin/factory.dart doctor
sh start.sh --offline --state "$HOME/.softwarefactory-dart-trial"
```

Open [the dashboard](http://127.0.0.1:8765), [sign in with GitHub](docs/projects/github-login.md) and [connect a project](docs/projects/project-overview.md). The trial keeps its data separate. The `--offline` flag skips the pilot refresh. Sign-in still requires internet access.

## Checkout quality checks

[Prepare a test-first implementation plan](docs/projects/work-orders.md#prepare-a-product-requirements-prompt) from a verified order and hand it to dai.

Checks tie analysis, tests and coverage to a Git revision. See the [checkout rules](docs/manual.md#checkout-quality-checks) and [workspace commands](docs/manual.md#check-the-dart-workspace) before submitting a change.

## Deutsch

Software Factory bündelt Aufgaben, Tests und Reviews für Flutter-Projekte in einem lokalen Dashboard. Aus einem GitHub-Issue wird ein Arbeitsauftrag. Beim Review siehst du, für welchen Commit die Testergebnisse gelten. Über den Merge entscheidest du.

Mit Docker Compose v2 kannst du das [fertige Paket starten](docs/manual.md#fertiges-docker-paket). Für den [Start aus dem Quellcode](docs/manual.md#schnellstart) gelten die Befehle oben. Öffne anschließend das [Dashboard](http://127.0.0.1:8765), melde dich mit GitHub an und wähle **DE**.

## Documentation · Dokumentation

| Topic | English | Deutsch |
| --- | --- | --- |
| Docker | [Compose setup](infrastructure/README.md#dart-compose) | [Docker Compose unter Linux](docs/manual.md#docker-compose-unter-linux) |
| Dashboard | [First review](docs/manual.md#review-walkthrough) | [Erster Auftrag](docs/manual.md#erster-auftrag) |
| Architecture | [Architecture and diagrams](docs/manual.md#architecture) | [Architektur und Diagramme](docs/manual.md#architektur) |
| Automation | [n8n workflows](docs/manual.md#n8n-automation) | [Automatisierung mit n8n](docs/manual.md#automatisierung-mit-n8n) |
| Help | [Troubleshooting](docs/manual.md#troubleshooting) | [Fehlerhilfe](docs/manual.md#fehlerhilfe) |
| Reference | [Full guide](docs/manual.md#english) | [Handbuch](docs/manual.md#deutsch) |

[Roadmap](docs/ROADMAP.md) · [Changelog](docs/CHANGELOG.md) · [Contributing](docs/CONTRIBUTING.md) · [Security](docs/SECURITY.md) · [Project history and attribution](docs/manual.md#project-history-and-attribution--herkunft-und-beiträge)

## Contributors ✨

Jonas Ermert directs the project. OpenAI Codex is an AI coding assistant. The [All Contributors key](https://allcontributors.org/emoji-key/) explains the roles below. Read [how to contribute](docs/CONTRIBUTING.md) and [how to report a vulnerability](docs/SECURITY.md).

Jonas Ermert leitet das Projekt. OpenAI Codex unterstützt als KI-Assistent bei Entwicklung, Tests und Dokumentation. Der [Rollenschlüssel](https://allcontributors.org/emoji-key/) erklärt die Beiträge. Lies vorher, [wie du mitmachen](docs/CONTRIBUTING.md#deutsch) und [eine Sicherheitslücke melden](docs/SECURITY.md#deutsch) kannst.

<!-- ALL-CONTRIBUTORS-LIST:START - Do not remove or modify this section -->
<!-- prettier-ignore-start -->
<!-- markdownlint-disable -->
<table>
  <tbody>
    <tr>
      <td align="center" valign="top" width="50%"><a href="https://github.com/jonasermert"><img src="https://avatars.githubusercontent.com/u/1409808?v=4&size=72" width="72px" height="72px" alt="Jonas Ermert"/><br /><sub><b>Jonas Ermert</b></sub></a><br /><a href="#ideas-jonasermert" title="Ideas, Planning, & Feedback">🤔</a> <a href="#projectManagement-jonasermert" title="Project Management">📆</a> <a href="#maintenance-jonasermert" title="Maintenance">🚧</a></td>
      <td align="center" valign="top" width="50%"><a href="https://github.com/codex"><img src="https://avatars.githubusercontent.com/u/267193182?v=4&size=72" width="72px" height="72px" alt="OpenAI Codex"/><br /><sub><b>OpenAI Codex</b></sub></a><br /><a href="https://github.com/codex" title="Code">💻</a> <a href="https://github.com/codex" title="Tests">⚠️</a> <a href="https://github.com/codex" title="Documentation">📖</a></td>
    </tr>
  </tbody>
</table>

<!-- markdownlint-restore -->
<!-- prettier-ignore-end -->

<!-- ALL-CONTRIBUTORS-LIST:END -->

## License · Lizenz

Copyright 2026 Jonas Ermert. Software Factory is available under the [Apache License 2.0](LICENSE). You may use, change and share it, including commercially, if you keep the license and mark your changes. Material from other projects keeps its own terms, listed in the [third-party notices](docs/THIRD_PARTY_NOTICES.md).

Die Software Factory steht unter der [Apache-Lizenz 2.0](LICENSE). Du darfst sie nutzen, ändern und weitergeben, auch kommerziell, wenn du die Lizenz beilegst und Änderungen kennzeichnest. Für Teile aus anderen Projekten gelten die Bedingungen in den [Hinweisen zu Drittanbietern](docs/THIRD_PARTY_NOTICES.md). Verbindlich ist der englische Lizenztext.
