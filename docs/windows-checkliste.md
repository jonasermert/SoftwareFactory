# Windows-Prüfliste

Diese Liste führt durch die offenen Windows-Prüfungen. Arbeite die Teile der Reihe nach ab und notiere jedes Ergebnis in der [Tabelle am Ende](#ergebnisse). Ein Fehlschlag ist auch ein Ergebnis: Notiere ihn und mach mit dem nächsten Teil weiter, sofern dort nichts anderes steht.

Die Nummern in der Spalte „Issues“ stammen aus dem privaten Repository, in dem Software Factory entstanden ist. Sie passen nicht zu den Issues hier.

| Teil | Was geprüft wird | Issues |
|---|---|---|
| [1](#teil-1-pakete-bauen) | Pakete ohne Python bauen | #1466 |
| [2](#teil-2-portable-app-ohne-adminrechte) | Portable App ohne Adminrechte | #1030 |
| [3](#teil-3-installation-mit-messung) | Installation mit automatischer Messung | #1031, #590, #77 |
| [4](#teil-4-fenster-und-monitore) | Fenster und Monitorwechsel | #1033 |
| [5](#teil-5-aufgabenlink-mit-zweiter-instanz) | Aufgabenlink mit zweiter Instanz | #896 |
| [6](#teil-6-tastatur-und-sprachausgabe) | Tastatur und Sprachausgabe | #926 |
| [7](#teil-7-deinstallieren-und-wiederherstellen) | Deinstallieren und wiederherstellen | #1036, #1037 |
| [8](#teil-8-update-und-rückkehr) | Update, Abbruch und Rückkehr | #590, #1035 |
| [9](#teil-9-dauerbetrieb) | Wiederholter Start und Dauerbetrieb | #1230 |
| [10](#teil-10-vergleich-mit-der-web-ansicht) | Vergleich mit der Web-Ansicht | #1032, #703 |
| [11](#teil-11-komponentengalerie) | Komponentengalerie | #917 |

[Was diese Liste nicht abdeckt](#nicht-abgedeckt)

## Vorbereitung

### Was du brauchst

- Windows 10 oder 11 auf einem x64-PC oder in einer x64-VM
- Ein **neues lokales Windows-Konto ohne Adminrechte**. Alle Teile laufen in diesem Konto. Lege keine echten Daten darin ab.
- Einen zweiten Monitor für Teil 4 und eine zweite Person für Teil 6

Installiere diese Programme. Windows fragt dabei nach dem Admin-Passwort.

| Programm | Hinweis |
|---|---|
| [Git für Windows](https://git-scm.com/download/win) | Standardeinstellungen |
| [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) | Alle Befehle unten laufen in PowerShell 7, nicht in „Windows PowerShell“ |
| [Visual Studio](https://visualstudio.microsoft.com/downloads/) | Auswahl **Desktopentwicklung mit C++** |
| [Inno Setup 6](https://jrsoftware.org/isdl.php) | Für alle Benutzer installieren, also im Standardordner |
| [Node.js](https://nodejs.org/) | Nur für Teil 10 |
| [Flutter 3.50.4](https://docs.flutter.dev/install/archive) | Im Testkonto in den Benutzerordner entpacken und `flutter\bin` in den PATH eintragen |

Schalte in den Windows-Einstellungen den **Entwicklermodus** ein. Flutter braucht ihn für Verknüpfungen beim Bauen. Schalte ihn nach der Prüfung wieder aus, wenn du ihn sonst nicht nutzt.

### GitHub-Anmeldung vorbereiten

Ab Version 2.0.0-rc.15 ist eine GitHub-App hinterlegt, und du musst hier nichts tun. Nur für eine eigene App oder eine ältere Version legst du eine an, wie unter [GitHub sign-in](github-login.md#provide-the-github-app-once) beschrieben, und trägst ihre **Client ID** im Testkonto ein. Die Client ID ist nicht geheim. Gib nie ein Client Secret ein.

```powershell
[Environment]::SetEnvironmentVariable('FACTORY_GITHUB_CLIENT_ID', 'DEINE_CLIENT_ID', 'User')
```

Hast du den Wert gesetzt, schließe danach PowerShell und öffne es neu.

### Umgebung notieren

```powershell
whoami /groups | Select-String 'S-1-5-32-544'
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, OSArchitecture
flutter --version
```

Die erste Zeile darf nichts ausgeben. Sonst hat das Konto Adminrechte und ist für Teil 2 und 3 ungeeignet.

## Teil 1: Pakete bauen

Du brauchst zwei Fassungen: die aktuelle und eine ältere für das Update in Teil 8. Das Repository ist privat. Git öffnet beim ersten Mal den Browser zur Anmeldung.

```powershell
git clone https://github.com/jonasermert/SoftwareFactory.git "$HOME\factory"
git clone https://github.com/jonasermert/SoftwareFactory.git "$HOME\factory-alt"
git -C "$HOME\factory-alt" checkout 8792b670
```

Baue beide Fassungen.

```powershell
Set-Location "$HOME\factory-alt"
./scripts/package-windows.ps1
Set-Location "$HOME\factory"
./scripts/package-windows.ps1
```

**Erwartet:** Beide Läufe enden ohne Fehler. Während des Baus öffnet sich kurz ein Fenster und schließt sich von selbst. In `.factory\dart-windows` liegen jeweils ein ZIP, ein Setup und `SHA256SUMS.txt`.

Notiere den Stand und prüfe, dass nichts verändert wurde. Der zweite Befehl darf nichts ausgeben.

```powershell
git rev-parse HEAD
git status --short
```

Aktualisiere `factory` ab jetzt nicht mehr. Alle Ergebnisse müssen zum selben Commit gehören.

Entpacke die beiden portablen Fassungen.

```powershell
New-Item -ItemType Directory "$HOME\test\neu", "$HOME\test\alt", "$HOME\test\profil-portabel"
Expand-Archive "$HOME\factory\.factory\dart-windows\SoftwareFactory-Dart-Windows-x64.zip" "$HOME\test\neu"
Expand-Archive "$HOME\factory-alt\.factory\dart-windows\SoftwareFactory-Dart-Windows-x64.zip" "$HOME\test\alt"
```

## Teil 2: Portable App ohne Adminrechte

```powershell
$env:FACTORY_STATE = "$HOME\test\profil-portabel"
& "$HOME\test\neu\SoftwareFactory.exe"
```

- [ ] Die App startet, ohne nach einem Admin-Passwort zu fragen.
- [ ] Die Anmeldung mit GitHub klappt und die Übersicht erscheint.
- [ ] Lege eine Aufgabe an, schließe die App und starte sie mit dem zweiten Befehl neu. Nach der Anmeldung ist die Aufgabe noch da.

**Gegenprobe:** Schließe die App. Benenne `$HOME\test\neu\engine` um und starte die App. Sie darf nicht so tun, als wäre alles in Ordnung. Notiere die Meldung und mach die Umbenennung rückgängig.

Schließe die App und entferne die Einstellung wieder. Sonst nutzt auch die installierte App dieses Profil.

```powershell
Remove-Item Env:FACTORY_STATE
```

## Teil 3: Installation mit Messung

Starte die Messung, **bevor** du etwas installierst. Nutze `--mode vm` statt `hardware`, wenn du in einer VM arbeitest.

```powershell
Set-Location "$HOME\factory"
dart run tools/windows_acceptance.dart --mode hardware
```

1. Warte auf die Aufforderung im Terminal.
2. Starte im Explorer `factory\.factory\dart-windows\SoftwareFactory-Dart-Setup-x64.exe`. Behalte den vorgeschlagenen Ordner bei.
3. Nimm am Ende den Haken bei „Launch Software Factory“ heraus. Das Setup ist auf Englisch. Schließe dann das Setup.
4. Drücke im Terminal die Eingabetaste.

**Erwartet:** Der Lauf endet ohne Fehler. In `.factory\dart-platform` liegt eine neue JSON-Datei. Alle Schritte darin sind bestanden. Hebe die Datei auf.

Wenn die Messung mit `fresh Windows account` abbricht, ist die App schon installiert. Deinstalliere sie und lösche nur den leeren Rest unter `%LOCALAPPDATA%\Programs\SoftwareFactory-Dart`.

- [ ] Starte die App über das Startmenü („Software Factory Dart Trial“) und melde dich an.
- [ ] Lege die Aufgabe „Prüfung Teil 3“ an. In diesem frischen Profil bekommt sie die Nummer 1.
- [ ] Importiere die JSON-Datei unter **Projekte → Abnahme → Bericht importieren**. Windows erscheint dort mit dem richtigen Commit.

## Teil 4: Fenster und Monitore

Die App speichert die Fensterposition derzeit **nicht**. Sie öffnet immer oben links auf dem Hauptmonitor. Das ist hier der erwartete Stand und kein Bedienfehler.

- [ ] Stelle für den zweiten Monitor eine andere Skalierung ein, zum Beispiel 150 %. Ziehe das Fenster hinüber und zurück. Schrift und Schaltflächen bleiben scharf und lesbar.
- [ ] Lass das Fenster auf dem zweiten Monitor und ziehe dessen Kabel. Das Fenster ist auf dem Hauptmonitor erreichbar.
- [ ] Schließe die App auf dem zweiten Monitor und starte sie neu. Notiere, wo sie erscheint.
- [ ] Trenne den zweiten Monitor bei geschlossener App und starte sie. Das Fenster ist sichtbar.

Entscheide danach, ob die App sich die Position merken soll. Falls ja, fehlt dafür noch Programmcode.

## Teil 5: Aufgabenlink mit zweiter Instanz

Lass die App geöffnet und angemeldet. Starte daneben eine zweite Instanz.

```powershell
$app = "$env:LOCALAPPDATA\Programs\SoftwareFactory-Dart"
& "$app\SoftwareFactory.exe" --task /tasks/1
```

- [ ] Ein zweites Fenster öffnet sich und verlangt eine eigene Anmeldung. Vorher ist kein Inhalt der Aufgabe zu sehen.
- [ ] Nach der Anmeldung öffnet sich „Prüfung Teil 3“.
- [ ] Ändere die Aufgabe im ersten Fenster. Speichere danach im zweiten Fenster eine andere Änderung, ohne vorher zu aktualisieren. Die App meldet, dass die Karte inzwischen geändert wurde, und überschreibt nichts.
- [ ] Melde dich im zweiten Fenster ab und wieder an. Es erscheint die Übersicht, nicht die Aufgabe.

**Gegenprobe:** `--task /tasks/999999` darf keine Aufgabe öffnen und die App nicht abstürzen lassen.

## Teil 6: Tastatur und Sprachausgabe

Diese Prüfung braucht **eine zweite Person**, die die App nicht gebaut hat. Schalte die Windows-Sprachausgabe mit **Strg + Windows + Eingabe** ein und lege die Maus weg.

1. Anmelden
2. Aufgaben öffnen
3. Eine neue Aufgabe anlegen und speichern
4. Dieselbe Aufgabe öffnen und ihren Status ändern
5. Abmelden

Notiere für jeden Schritt, welche Tasten nötig waren, was tatsächlich gesprochen wurde und wohin der Fokus sprang. Notiere jede Stelle, an der es nicht weiterging, mit den Schritten dorthin.

Übertrage das Ergebnis in `$HOME\test\sprachausgabe.json`. Verwende keine echten Namen. Trage bei `actual` nur die Schritte ein, die wirklich gelungen sind. Setze `reader` nur auf `true`, wenn die Sprachausgabe die Schritte verständlich vorgelesen hat.

```json
{
  "author": "person-1",
  "tester": "person-2",
  "expected": ["Anmelden", "Aufgaben", "Neue Aufgabe", "Status", "Abmelden"],
  "actual": ["Anmelden"],
  "reader": false,
  "blockers": 1
}
```

```powershell
Set-Location "$HOME\factory"
dart run packages/factory_cli/bin/factory.dart trial 669 --input "$HOME\test\sprachausgabe.json"
```

Das unveränderte Beispiel fällt mit Absicht durch.

## Teil 7: Deinstallieren und wiederherstellen

Der Uninstaller fragt derzeit **nicht**, ob das Profil gelöscht werden soll. Er behält es immer.

1. Öffne **Daten & Backups** in der App und wähle **Jetzt sichern**. Notiere den Dateinamen.
2. Lege danach die Aufgabe „Nach der Sicherung“ an und schließe die App.
3. Kopiere das Profil und halte die Prüfsummen fest.

```powershell
$app = "$env:LOCALAPPDATA\Programs\SoftwareFactory-Dart"
$profil = "$env:LOCALAPPDATA\SoftwareFactory-Dart"
Copy-Item $profil "$HOME\test\profil-kopie" -Recurse
$vorher = Get-ChildItem $profil -Recurse -File | Get-FileHash
```

4. Deinstalliere **Software Factory Dart Trial** in den Windows-Einstellungen. Lass dieses PowerShell-Fenster offen und vergleiche.

```powershell
$nachher = Get-ChildItem $profil -Recurse -File | Get-FileHash
Compare-Object $vorher $nachher -Property Path, Hash
Test-Path "$app\SoftwareFactory.exe"
```

**Erwartet:** Der Vergleich gibt nichts aus, der letzte Befehl meldet `False`.

5. Lege das alte Profil beiseite und installiere mit demselben Setup neu.

```powershell
Rename-Item $profil "SoftwareFactory-Dart-teil7"
```

- [ ] Die App startet mit einem leeren Profil. Melde dich an.
- [ ] Wähle **Daten & Backups → SQLite importieren** und nimm die notierte Datei aus `$HOME\test\profil-kopie\backups`.
- [ ] Die App meldet dich ab. Nach der neuen Anmeldung ist „Prüfung Teil 3“ da, „Nach der Sicherung“ aber nicht.

**Gegenprobe:** Versuche, eine umbenannte Textdatei mit der Endung `.sqlite3` zu importieren. Die App lehnt sie ab und die Aufgaben bleiben unverändert.

## Teil 8: Update und Rückkehr

### Rückkehr der Engine

Der Befehl legt eigene Wegwerfprofile an und ändert deine Installation nicht.

```powershell
Set-Location "$HOME\factory"
dart run tools/desktop_recovery.dart upgrade "$HOME\test\alt\engine\bin\factory_server.exe" "$HOME\test\neu\engine\bin\factory_server.exe" 2
```

**Erwartet:** `Upgrade, candidate restart and rollback passed.`

### Update der installierten App

1. Schließe und deinstalliere die App. Lege das Profil beiseite. Öffne nie ein Profil der neuen Fassung mit der alten.

```powershell
Rename-Item "$env:LOCALAPPDATA\SoftwareFactory-Dart" "SoftwareFactory-Dart-teil8"
```

2. Installiere die **alte** Fassung aus `factory-alt\.factory\dart-windows`. Starte sie, melde dich an und lege „Vor dem Update“ an. Erstelle eine Sicherung und schließe die App.
3. Starte das **neue** Setup und klicke auf **Abbrechen**, während es Dateien kopiert. Das geht schnell. Notiere, falls du den Moment nicht erwischst.
4. Prüfe, welche Fassung installiert ist, ohne die App zu starten.

```powershell
Get-Content "$env:LOCALAPPDATA\Programs\SoftwareFactory-Dart\engine\factory-commit.txt"
git -C "$HOME\factory-alt" rev-parse HEAD
git -C "$HOME\factory" rev-parse HEAD
```

5. Installiere die alte Fassung erneut über die abgebrochene Installation und starte sie.
   - [ ] „Vor dem Update“ ist noch da.
6. Schließe die App, installiere die neue Fassung vollständig und starte sie.
   - [ ] `factory-commit.txt` enthält jetzt den neuen Commit.
   - [ ] „Vor dem Update“ und die Sicherung sind noch da.

## Teil 9: Dauerbetrieb

Schließe die App. Der erste Block startet die Engine nach jeder Wiederherstellung 20-mal, insgesamt fünfmal hintereinander. Er bricht beim ersten Fehler ab.

```powershell
Set-Location "$HOME\factory"
$engine = "$HOME\test\neu\engine\bin\factory_server.exe"
foreach ($runde in 1..5) {
  dart run tools/desktop_recovery.dart $engine 20
  if ($LASTEXITCODE) { "Runde $runde fehlgeschlagen"; break }
}
Get-Process factory_server -ErrorAction SilentlyContinue
```

**Erwartet:** Fünf Erfolgsmeldungen. Der letzte Befehl gibt nichts aus, es bleibt also kein Prozess übrig.

Der zweite Block prüft Speicher, Antwortzeit und die Wiederherstellung nach einem Absturz.

```powershell
& $engine soak "$HOME\test\dauerlauf.jsonl" --cycles 5000 --mib 512 --ms 2000
```

**Erwartet:** `"passed": true` und `"consistent": true`. Einträge unter `ack_lost` sind gewollt, der Test verliert absichtlich jede dritte Bestätigung. Starte diesen Test nicht über `dart run`. Dort überschreitet er das Speicherlimit, ohne dass die App schuld ist.

## Teil 10: Vergleich mit der Web-Ansicht

Der Test verweigert die Arbeit, solange Factory-Einstellungen gesetzt sind. Die erste Zeile entfernt eine eigene Client ID nur für dieses Fenster.

```powershell
Remove-Item Env:FACTORY_GITHUB_CLIENT_ID -ErrorAction SilentlyContinue
Set-Location "$HOME\factory\apps\web"
npm ci
npm run build
Set-Location "$HOME\factory\packages\factory_browser"
dart run playwright install chromium firefox webkit
$env:DART_TEST_DESKTOP_BINARY = "$HOME\test\neu\engine\bin\factory_server.exe"
foreach ($browser in 'chromium', 'firefox', 'webkit') {
  $env:FACTORY_BROWSER = $browser
  dart test -r expanded test/desktop_comparison_test.dart
}
Remove-Item Env:FACTORY_BROWSER, Env:DART_TEST_DESKTOP_BINARY
```

**Erwartet:** Dreimal `All tests passed!`.

Für #703 fehlt danach noch ein sichtbarer Unterschied zwischen beiden Plattformen. Notiere mindestens einen aus den Teilen 2 bis 7, zum Beispiel **Fenster und Start**, das es nur unter Windows gibt.

## Teil 11: Komponentengalerie

Arbeite in einer Kopie, damit das Repository unverändert bleibt.

```powershell
Copy-Item "$HOME\factory\examples\widget_gallery" "$HOME\test\galerie" -Recurse
Set-Location "$HOME\test\galerie"
flutter create --platforms=windows .
flutter pub get
flutter test --no-pub test/gallery_test.dart
flutter run -d windows
```

Beende die App mit `q` und starte danach die Web-Fassung.

```powershell
flutter run -d chrome
```

- [ ] Beide zeigen dieselben Bausteine und Zustände.
- [ ] Unter 480 Pixeln stehen die Vorschauen untereinander, ab 480 Pixeln nebeneinander.
- [ ] Textgröße und Leserichtung wirken in beiden gleich.
- [ ] Mache je ein Bildschirmfoto derselben Ansicht.

## Ergebnisse

Kopiere diese Vorlage und fülle sie aus. Schreibe „nicht geprüft“, wenn du etwas ausgelassen hast. Entferne Benutzernamen, private Pfade und Namen privater Repositories.

```text
Commit:
Windows-Version:
PC oder VM:
Flutter-Version:

Teil | bestanden / fehlgeschlagen / nicht geprüft | Beobachtung
1    |                                            |
2    |                                            |
3    |                                            |
4    |                                            |
5    |                                            |
6    |                                            |
7    |                                            |
8    |                                            |
9    |                                            |
10   |                                            |
11   |                                            |
```

Hebe zusätzlich auf: die JSON-Datei aus Teil 3, `sprachausgabe.json`, `dauerlauf.jsonl`, `SHA256SUMS.txt` und die Bildschirmfotos.

### Aufräumen

Hebe zuerst die Ergebnisse außerhalb des Testkontos auf. Danach kannst du das ganze Testkonto in den Windows-Einstellungen löschen. Damit verschwinden App, Profile und Client ID.

## Nicht abgedeckt

| Issue | Warum |
|---|---|
| #1081 | Temporäre Windows-Konten für Jobs gibt es im Code noch nicht. Hier fehlt Entwicklung, keine Prüfung. |
| #768 | Du musst zuerst eine echte Windows-App mit Offline-Modus auswählen und freigeben. |
| #77 | Diese Liste liefert nur den Windows-Teil. Der Raspberry Pi und der AMD64-Server fehlen weiterhin. |
| #1466 | Diese Liste liefert den nativen Windows-Nachweis. Docker und CI gehören zu eigenen Prüfungen. |

Hintergrund: [Windows](windows.md) · [Plattformabnahme](platform-acceptance.md) · [GitHub-Anmeldung](github-login.md)
