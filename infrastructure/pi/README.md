# SoftwareFactory mit n8n auf dem Raspberry Pi

Das ZIP enthält das Flutter-Webdashboard, den Dart-Server mit SQLite, den nativen Starter `pi` und acht n8n-Vorlagen. Beide Dienste laufen lokal in Docker. Die Weboberflächen sind nur über den Pi selbst oder einen SSH-Tunnel erreichbar. Zeitpläne bleiben bei der Neuinstallation ausgeschaltet.

**Voraussetzungen** sind Raspberry Pi OS 64 Bit mit glibc, ein lokaler Docker-Daemon mit Zugriff für dein Benutzerkonto, Compose v2 mit `up --wait`, Buildx, `tar`, `chmod` und `unzip`. Der erste Start benötigt Internet für die Basisimages und n8n. Für Sicherungen wird `busybox:1.37.0` geladen. Auf dem Pi brauchst du für das Dashboard kein separates Dart- oder Flutter-SDK. Betreibe den Stack unter einem eigenen Benutzer und gib nur vertrauenswürdigen Personen Docker-Zugriff.

## 1. In einen neuen Ordner entpacken

Kopiere `SoftwareFactory-n8n-Pi-arm64.zip` ins Home-Verzeichnis auf dem Pi. Lass eine vorhandene Installation in ihrem bisherigen Ordner. Prüfe den extern erhaltenen SHA-256-Wert des ZIP vor dem Entpacken. Die interne Liste erkennt beschädigte Dateien, sie ist keine Signatur.

```bash
cd ~
uname -m
docker info --format '{{.Architecture}}'
docker compose version
docker buildx version
sha256sum SoftwareFactory-n8n-Pi-arm64.zip
mkdir -m 700 factory-neu
unzip -q SoftwareFactory-n8n-Pi-arm64.zip -d factory-neu
cd ~/factory-neu/pi-stack
chmod +x pi
./pi verify
```

Beide Architekturausgaben sollten `aarch64` oder `arm64` zeigen. Arbeite immer im Verzeichnis `pi-stack`. Das enthaltene `start.sh` leitet seine Argumente an `./pi` weiter.

## 2a. Erste Installation

```bash
./pi start
./pi status
```

`start` erzeugt lokal einen zufälligen 32-Byte-Schlüssel in `factory-token.txt` und schreibt dessen SHA-256-Wert in `.env`. n8n verschlüsselt das Header-Credential in seiner eigenen Datenbank. Das Dashboard bekommt nur den Hash. Der Starter importiert die acht inaktiven Workflows einmal und führt „Local notifications“ aus. Dieser Test liest den lokalen Benachrichtigungsstand. Danach prüft er beide HTTP-Dienste. Wenn der Import unterbrochen wurde, behebe die Ursache und wiederhole `./pi start`. Die IDs und der letzte abgeschlossene Schritt stehen in `.pi/state.json`.

Öffne danach das Dashboard und melde dich [mit GitHub an](../../docs/projects/github-login.md). Wer sich zuerst anmeldet, wird Administrator dieser Installation. Richte anschließend das separate n8n-Konto ein.

## 2b. Vorhandenes Paket übernehmen

**Vor der Übernahme** die bisherige Installation unabhängig sichern. Bei einem bereits neueren n8n zuerst dieselbe geprüfte Image-Version über `N8N_IMAGE` in `.env` festlegen. Ein Downgrade kann eine bestehende Datenbank unbrauchbar machen. Der Standard aus der Vorlage ist `docker.n8n.io/n8nio/n8n:2.50.20`.

1. Im bisherigen Ordner `docker compose stop` ausführen. Auch einen früheren separaten n8n-Stack anhalten. Die Volumes `n8n-pi_n8n_data` und `softwarefactory-dart_dart-board` bleiben erhalten. Niemals beide Stacks gleichzeitig starten.
2. Aus dem alten Paket `.env`, `factory-token.txt` und `reports/` übernehmen, soweit vorhanden. Das Dashboard benötigt mindestens den bisherigen Digest oder den passenden Token. Bei einem extern gesetzten `N8N_ENCRYPTION_KEY` unbedingt den ursprünglichen Wert beibehalten. Bei automatisch erzeugtem Schlüssel bleibt dieser im n8n-Volume. Der Starter liest einfache `NAME=Wert`-Zeilen ohne Shell-Ausdrücke oder Anführungszeichen. Erlaubte Felder stehen in `env.example`.
3. Im neuen Paket `./pi adopt` ausführen. Der Starter lehnt belegte Volumes ab und sichert die vorhandenen Volumes vor dem Start in `backups/`. Er importiert keine Vorlagen in ein bereits vorhandenes n8n-Volume. Bestehende Zeitpläne können mit n8n wieder anlaufen. Bestehende Benutzer behalten ihre Passwörter. Nur bei einem neuen Dashboard `./pi admin` ausführen.
4. Falls das bisherige n8n noch keine Factory-Vorlagen hat und der passende Token vorliegt, einmalig `./pi stop` und `./pi connect` ausführen. Das legt einen neuen Satz mit eigenen IDs an. Bei bereits importierten Workflows diesen Schritt überspringen, um doppelte Zeitpläne zu vermeiden.

Beispiel für die bisherige Installation unter `~/pi-stack` mit vorhandenem Token und Dashboard.

```bash
(cd ~/pi-stack && docker compose stop)
cd ~/factory-neu/pi-stack
cp -p ~/pi-stack/.env ~/pi-stack/factory-token.txt .
cp -a ~/pi-stack/reports .
./pi adopt
./pi status
```

Wenn du später bereits **dieses** Starterformat aktualisierst, zuerst `./pi stop` und `./pi backup` im bisherigen Paket ausführen. Kopiere zusätzlich `.pi/state.json` in das private `.pi/` des geprüften neuen Pakets und verwende `./pi start`. Übertrage nur lokale Einstellungen, eigene Berichte und gegebenenfalls das separate Runner-Verzeichnis. Bewahre das bisherige Paket für eine Wiederherstellung auf.

Der Starter prüft die gespeicherte Phase und die eindeutigen IDs vor dem
Start. Bei einer beschädigten Zustandsdatei kannst du den Stack mit
`./pi stop` anhalten und die geprüfte Kopie aus der Sicherung übernehmen.

## 3. Vom Mac oder Windows-PC öffnen

Auf dem Rechner mit dem Browser den SSH-Benutzer und die IP-Adresse des Pi einsetzen. Lass das Terminal während der Sitzung offen.

```bash
ssh -N -o ExitOnForwardFailure=yes -L 127.0.0.1:8765:127.0.0.1:8765 -L 127.0.0.1:5678:127.0.0.1:5678 BENUTZER@PI-IP
```

- [SoftwareFactory öffnen](http://127.0.0.1:8765) und unter **Projekte → Automatisierung** die Verbindung prüfen.
- [n8n öffnen](http://localhost:5678) und beim ersten Start das Besitzerkonto anlegen. „SoftwareFactory — health probe“ manuell ausführen. Danach „Local notifications“ prüfen. Gewünschte Zeitpläne erst nach einem erfolgreichen manuellen Test veröffentlichen.
- Das Schließen des Tunnels lässt beide Dienste weiterlaufen. Die Docker-Neustartrichtlinie ist `unless-stopped`. Das Paket richtet keinen öffentlichen Webhook oder Reverse Proxy ein.

![SoftwareFactory mit Automatisierungsübersicht](../../docs/screenshots/automation-dashboard.png)

![Beispiel einer manuellen n8n-Ausführung](../../docs/screenshots/n8n-execution.png)

## 4. Welche Funktionen laufen lokal?

| Workflow | Bei Veröffentlichung | Voraussetzung und Ergebnis |
|---|---|---|
| Health | alle 15 Minuten | Prüft die Erreichbarkeit von Shelf. |
| Local notifications | alle 5 Minuten | Sammelt offene Prüfungen und Fehler im lokalen Posteingang. |
| Agent handoffs | alle 15 Minuten | Schlägt Aufgaben für freie Agenten vor. Die Freigabe bleibt beim Benutzer. |
| Issue triage | alle 15 Minuten | Liest mit freigeschaltetem GitHub-Zugang offene Issues. |
| Pull request review | alle 15 Minuten | Zeigt offene PRs zur Prüfung. |
| Flutter quality checks | alle 2 Stunden | Prüft Analyse und Tests des freigegebenen Commits. |
| Dependency monitoring | täglich um 08 Uhr | Prüft Paketversionen im Flutter-Projekt. |
| Release verification | stündlich | Prüft einen vorhandenen Release-Kandidaten mit passender Revision und den erforderlichen Nachweisen. |

Zeitzone ist Europe/Berlin. `blocked` bedeutet, dass eine Voraussetzung fehlt. Prüfe den Grund im Dashboard. Eine erfolgreiche HTTP-Anfrage allein bestätigt keine erfolgreiche Fachprüfung. Es gibt keine automatischen Merges, Veröffentlichungen oder externen KI-Zugänge. Die [Workflow-Beschreibung](../../docs/automation/n8n.md) erklärt die Prüfungen im Detail. Ihre manuellen Importbefehle gelten für den allgemeinen Compose-Stack.

### Optionaler GitHub-Lesezugriff

Stoppe den Stack mit `./pi stop`. Setze `FACTORY_N8N_PROJECT` in `.env` auf den registrierten Projektschlüssel, standardmäßig `softwarefactory`. Lege mit `umask 077` und einem lokalen Editor die Datei `github-token.txt` an. Trage nur den Token ein. Beschränke ihn auf das ausgewählte Repository und benötigte Leserechte für Metadaten, Inhalte, Issues und Pull Requests. Starte `./pi start` und aktualisiere das Projekt im Dashboard. Nur das Dashboard erhält die schreibgeschützt eingehängte Datei. Entferne zum Abschalten die Datei bei gestopptem Stack, starte erneut und widerrufe den Token auf GitHub.

### Optionaler Flutter-Prüflauf

Nur für eigenen, geprüften Code verwenden. Tests laufen mit den Rechten des Dashboard-Dienstes und können auf dessen Board zugreifen. Halte den Runner frei von privaten Schlüsseln und entferne zuvor `github-token.txt`. Der Starter sperrt die Kombination beider Profile. Das Projekt `softwarefactory` ist im Katalog kein Flutter-Projekt.

1. Nach der Grundeinrichtung `./pi stop` aufrufen. Unter `runner/flutter` ein vertrauenswürdiges Linux-ARM64-Flutter-SDK mit Git-Metadaten bereitstellen. Unter `runner/project` eine eigene saubere Arbeitskopie mit Git-Remote, aktiver Branch, `pubspec.yaml` und `pubspec.lock` ablegen. Projektname und Herkunft müssen zu `softwarefactory/config/projects.yaml` passen, etwa für `demoexpenses`.
2. Vor dem Eigentümerwechsel mit `git -C runner/project status --porcelain` und `git -C runner/project rev-parse HEAD` prüfen. Setze `FACTORY_N8N_PROJECT=demoexpenses` und `FACTORY_N8N_COMMIT` auf die vollständig geprüfte, 40-stellige Commit-ID in `.env`. Den Digest beibehalten.
3. Nur für diese dedizierten Kopien die Rechte für den Containerbenutzer setzen. Der lokale Benutzer muss die angegebenen Dateien weiterhin prüfen können.

```bash
mkdir -p runner/home runner/pub-cache
sudo chown -R 10001:10001 ./runner
./pi prepare
./pi start
```

`prepare` installiert die gesperrten Projektabhängigkeiten mit Internetzugriff in einem temporären Container, der nur `runner/` eingebunden hat. Das erste Laden des SDK-Caches kann dauern. Danach die beiden Workflows manuell testen. Änderungen am Checkout oder am freigegebenen Commit blockieren den Lauf. Zum Abschalten `./pi stop` ausführen, `FACTORY_N8N_COMMIT` entfernen und erneut starten.

## 5. Betrieb und Datensicherung

```bash
./pi status
./pi stop
./pi backup
./pi verify-backup backups/ZEITSTEMPEL
./pi start
```

`backup` schreibt pro vorhandenem gestopptem Volume ein geprüftes `.tar.gz` sowie die vorhandene lokale Konfiguration, den Factory-Token und die Zustandsdatei in einen privaten Zeitstempelordner. Ordner mit Endung `.partial` sind unvollständig. Kopiere bei der Übertragung auch die erzeugte `SHA256SUMS`. Mit `verify-backup` prüfst du den kopierten Ordner vor der Wiederherstellung. Der Befehl liest die Dateien lokal und benötigt kein Docker. Er erwartet die Prüfsummenliste aus dem neuen Sicherungsformat.

Sichere Berichte, eigene Runner-Dateien und GitHub-Zugang separat. Bewahre Sicherungen verschlüsselt außerhalb des Pi auf. Teile weder `.env` noch `.pi/`, Datenbanken, Schlüssel oder Sicherungen.

Teste eine Wiederherstellung zunächst in einem **neuen leeren** Volume. Die folgenden Befehle auf dem Pi aus dem Sicherungsordner stellen eine Kopie der n8n-Daten her. Wiederhole den Vorgang für `softwarefactory-dart_dart-board.tar.gz` mit einem weiteren neuen Volume.

```bash
restore_volume=$(docker volume create)
docker run --rm -i --network none -v "$restore_volume:/restore" busybox:1.37.0 tar xzpf - -C /restore < n8n-pi_n8n_data.tar.gz
docker volume inspect "$restore_volume"
```

Für eine vollständige Wiederherstellung auf einem **frischen** Host die beiden noch nicht vorhandenen Originalnamen bei `docker volume create` angeben und jeweils das passende Archiv wie oben einspielen. Bei gestoppten Diensten die gesicherte `.env` und `factory-token.txt` zurückkopieren. Falls vorhanden, `state.json` nach `.pi/state.json` kopieren. Dann mit derselben n8n-Version `./pi start` verwenden, ohne Zustandsdatei `./pi adopt`. Anschließend Konten, alte Aufgaben und den manuellen Workflow prüfen. Überschreibe niemals laufende Daten.

## Wenn der Start stockt

- `./pi verify` meldet einen Fehler. Entpacke das Original in ein neues Verzeichnis. Ändere nur lokale Konfigurationsdateien.
- Docker meldet ein fehlendes Image. Prüfe Netzwerk, freien Speicher mit `df -h` und den ARM64-Tag. In `.env` lässt sich ein geprüfter Tag oder Digest über `N8N_IMAGE` setzen. Bei einer Bestandsdatenbank keine ältere Version erzwingen.
- `./pi status` zeigt gestoppte Dienste. Prüfe lokal `docker compose -p softwarefactory-pi logs --tail 60 dashboard n8n` und behandle Ausgaben als vertraulich. Bei Portkonflikten zuerst den anderen Dienst identifizieren.
- HTTP 403. Prüfe Projektschlüssel, Credential „Factory local“, Header `X-Factory-Automation` und den bisherigen Digest. Die interne Adresse bleibt `http://dashboard:8765`. Leite den Header niemals an fremde Hosts weiter.
- Der Pi wurde während des Imports ausgeschaltet. Wiederhole `./pi start` im selben Ordner. Lösche die Zustandsdatei nicht. Prüfe private Restdateien in `.pi/` erst nach dem Stoppen aller Importvorgänge.
