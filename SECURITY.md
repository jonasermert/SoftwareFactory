# Security

[English](#english) · [Deutsch](#deutsch)

## English

### Report a vulnerability

1. Do not describe the problem in a public issue, pull request or discussion.
2. Open **Security → Advisories → Report a vulnerability** in this repository. Only the maintainers see the report.
3. If that button is missing, open an issue titled `Security contact requested` without any details. A maintainer will arrange a private channel.

Include the version from `VERSION`, your platform, the steps to reproduce and what an attacker could do. Use invented data. Never send working tokens, passwords or board databases. If a real key was exposed, revoke it first.

This is a small project without guaranteed response times. Please allow time for a fix before you publish details.

### Supported versions

Only the latest release receives fixes. Versions with `-rc` in their name are release candidates and get no fixes of their own.

### What matters most

- Someone sees projects, tasks or reports of another account.
- Sign-in, sessions, roles or the n8n key can be bypassed.
- The server becomes reachable from other computers without an explicit setting.
- Flutter checks or the terminal reach folders that were not shared.
- Secrets appear in logs, exports, backups or bundles.

### Known limits

- The server accepts connections from its own computer only. Operating it as a public service is not supported. See the [current limits](docs/projects/github-login.md#current-limits).
- Flutter checks run code from the checked project. Connect only projects you trust.
- Problems in Flutter, Dart, n8n or other dependencies belong to those projects. Tell us as well if Software Factory makes them exploitable.

## Deutsch

### Sicherheitslücke melden

1. Beschreibe das Problem nicht in einem öffentlichen Issue, Pull Request oder einer Diskussion.
2. Öffne in diesem Repository **Security → Advisories → Report a vulnerability**. Nur die Betreuer sehen die Meldung.
3. Fehlt der Knopf, lege ein Issue mit dem Titel `Security contact requested` ohne weitere Angaben an. Ein Betreuer vereinbart dann einen privaten Weg.

Nenne die Version aus `VERSION`, dein System, die Schritte zum Nachstellen und die möglichen Folgen. Verwende erfundene Daten. Schicke niemals gültige Schlüssel, Passwörter oder Board-Datenbanken. Wurde ein echter Schlüssel sichtbar, sperre ihn zuerst.

Das Projekt ist klein und kann keine Antwortzeiten zusagen. Bitte warte mit der Veröffentlichung von Einzelheiten, bis eine Korrektur möglich war.

### Unterstützte Versionen

Nur die neueste Version erhält Korrekturen. Versionen mit `-rc` im Namen sind Vorabversionen und bekommen keine eigenen Korrekturen.

### Besonders wichtig

- Jemand sieht Projekte, Aufgaben oder Berichte eines anderen Kontos.
- Anmeldung, Sitzungen, Rollen oder der n8n-Schlüssel lassen sich umgehen.
- Der Server ist ohne ausdrückliche Einstellung von anderen Computern erreichbar.
- Flutter-Prüfungen oder das Terminal erreichen nicht freigegebene Ordner.
- Geheime Daten stehen in Protokollen, Exporten, Sicherungen oder Paketen.

### Bekannte Grenzen

- Der Server nimmt nur Verbindungen vom eigenen Computer an. Ein öffentlicher Betrieb wird nicht unterstützt. Siehe [aktuelle Grenzen](docs/projects/github-login.md#current-limits).
- Flutter-Prüfungen führen Code des geprüften Projekts aus. Verbinde nur Projekte, denen du vertraust.
- Fehler in Flutter, Dart, n8n oder anderen Abhängigkeiten gehören zu den jeweiligen Projekten. Melde sie zusätzlich hier, wenn sie durch die Software Factory ausnutzbar werden.
