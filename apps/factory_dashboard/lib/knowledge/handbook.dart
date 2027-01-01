/// Short guides that ship with the dashboard. They need no project, index or
/// server setting, so the Knowledge page always has something to read.
///
/// Each guide summarizes the linked file in docs/. Update both together.
library;

typedef GuideText = ({String title, List<String> body});
typedef Guide = ({String topic, String doc, GuideText en, GuideText de});

const _docs = 'https://github.com/jonasermert/softwarefactory/blob/main/docs';

String guideLink(Guide guide) => '$_docs/${guide.doc}.md';

GuideText guideText(Guide guide, String language) =>
    language == 'de' ? guide.de : guide.en;

String _plain(String value) => value.toLowerCase().replaceAll('ß', 'ss');

/// Every word has to occur in the title or text of the shown language.
/// Guides with a match in the title come first.
List<Guide> findGuides(String query, String language) {
  final words = RegExp(
    r'[\p{L}\p{N}]+',
    unicode: true,
  ).allMatches(_plain(query)).map((m) => m[0]!).toList();
  if (words.isEmpty) return query.trim().isEmpty ? guides : const [];
  final first = <Guide>[], rest = <Guide>[];
  for (final guide in guides) {
    final text = guideText(guide, language);
    final title = _plain(text.title);
    final all = '$title ${_plain(text.body.join(' '))}';
    if (!words.every(all.contains)) continue;
    (words.any(title.contains) ? first : rest).add(guide);
  }
  return [...first, ...rest];
}

const guides = <Guide>[
  (
    topic: 'Get started',
    doc: 'projects/github-login',
    en: (
      title: 'Sign in with GitHub',
      body: [
        'Choose “Sign in with GitHub” and enter the code shown at GitHub. The GitHub App is included, so there is nothing to prepare.',
        'The first person on an empty profile becomes its administrator. Everyone else works as a developer with their own projects.',
        'A session ends after eight hours or when the server restarts. Then sign in again.',
      ],
    ),
    de: (
      title: 'Mit GitHub anmelden',
      body: [
        'Wähle „Mit GitHub anmelden“ und gib den angezeigten Code bei GitHub ein. Die GitHub App ist enthalten, du musst nichts vorbereiten.',
        'Wer sich auf einem leeren Profil zuerst anmeldet, wird Administrator. Alle weiteren Personen arbeiten als Entwickler mit ihren eigenen Projekten.',
        'Eine Sitzung endet nach acht Stunden oder bei einem Neustart des Servers. Melde dich dann neu an.',
      ],
    ),
  ),
  (
    topic: 'Get started',
    doc: 'projects/project-overview',
    en: (
      title: 'Connect or clone a project',
      body: [
        'Open Projects → Checkouts as an administrator. “Scan folders” finds Flutter projects on the computer that runs Software Factory. “Link checkout” connects one without changing the folder.',
        'If the project is only on GitHub, choose “Clone project”, select a folder and then “Clone here”.',
        'In Docker, projects are kept in the volume “projects”, shown as /projects. They survive restarts and updates. The command “docker compose -f compose/compose.yaml down -v” deletes them.',
      ],
    ),
    de: (
      title: 'Projekt verbinden oder klonen',
      body: [
        'Öffne als Administrator Projekte → Checkouts. „Ordner durchsuchen“ findet Flutter-Projekte auf dem Rechner, auf dem die Software Factory läuft. „Checkout verknüpfen“ verbindet ein Projekt, ohne den Ordner zu ändern.',
        'Liegt das Projekt nur auf GitHub, wähle „Projekt klonen“, dann einen Ordner und „Hier klonen“.',
        'In Docker liegen die Projekte im Volume „projects“, sichtbar als /projects. Sie bleiben bei Neustart und Update erhalten. Der Befehl „docker compose -f compose/compose.yaml down -v“ löscht sie.',
      ],
    ),
  ),
  (
    topic: 'Get started',
    doc: 'projects/setup-check',
    en: (
      title: 'Check the setup',
      body: [
        'Projects → Setup checks the profile, database, Git, Flutter and GitHub access. It changes no settings.',
        'Fix what is reported on the affected computer and choose “Check again”. After a change to PATH or an environment variable, restart Software Factory first.',
        '“Restricted” concerns an optional function. The board works without Git and Flutter.',
      ],
    ),
    de: (
      title: 'Einrichtung prüfen',
      body: [
        'Projekte → Einrichtung prüft Profil, Datenbank, Git, Flutter und den Zugang zu GitHub. Einstellungen ändert die Prüfung nicht.',
        'Behebe gemeldete Probleme auf dem betroffenen Rechner und prüfe erneut. Nach einer Änderung an PATH oder einer Umgebungsvariable starte die Software Factory vorher neu.',
        '„Eingeschränkt“ betrifft eine optionale Funktion. Das Board funktioniert auch ohne Git und Flutter.',
      ],
    ),
  ),
  (
    topic: 'Plan work',
    doc: 'projects/work-orders',
    en: (
      title: 'Write a work order',
      body: [
        'A work order describes one change in one project and how the result is checked. Open a card under Tasks and choose “Work order”.',
        'Enter the issue number, goal, scope, acceptance criteria, limits and required tests. “Preview check” shows what is missing.',
        '“Export JSON” saves the version in the board. It starts nothing and does not change GitHub. Entries you did not export are lost when you close the dialog.',
      ],
    ),
    de: (
      title: 'Arbeitsauftrag schreiben',
      body: [
        'Ein Arbeitsauftrag beschreibt eine Änderung in einem Projekt und wie das Ergebnis geprüft wird. Öffne unter Aufgaben eine Karte und wähle „Arbeitsauftrag“.',
        'Trage Issue-Nummer, Ziel, Umfang, Abnahmekriterien, Grenzen und nötige Tests ein. „Vorschau prüfen“ zeigt, was fehlt.',
        '„JSON exportieren“ speichert die Version im Board. Gestartet wird dabei nichts und GitHub bleibt unverändert. Nicht exportierte Eingaben gehen beim Schließen verloren.',
      ],
    ),
  ),
  (
    topic: 'Plan work',
    doc: 'projects/approvals',
    en: (
      title: 'Have an order approved',
      body: [
        'Open Tasks → Approval center. First someone other than the author checks the specification, then the review follows for exactly this commit.',
        'Administrators decide on orders written by others, operators do so in their own projects. Developers and viewers can only read.',
        'A new commit or a changed order needs a new decision. An approval starts no agent and merges nothing.',
      ],
    ),
    de: (
      title: 'Auftrag freigeben lassen',
      body: [
        'Öffne Aufgaben → Freigabecenter. Zuerst prüft jemand anderes als der Autor die Spezifikation, danach folgt das Review für genau diesen Commit.',
        'Administratoren entscheiden über Aufträge anderer, Operatoren nur in ihren eigenen Projekten. Entwickler und Betrachter können nur lesen.',
        'Ein neuer Commit oder ein geänderter Auftrag braucht eine neue Entscheidung. Eine Freigabe startet keinen Agenten und mergt nichts.',
      ],
    ),
  ),
  (
    topic: 'Plan work',
    doc: 'automation/agent-runs',
    en: (
      title: 'Let an agent carry out an order',
      body: [
        'Claude Code can carry out a saved work order in a closed container. You get a tested branch that you check yourself. It never merges.',
        'This is off by default. It needs the Docker installation with the additional agent file, an administrator account and either an Anthropic API key or a local model. Connect your own key under My account → Profile or use the key of the server. Anthropic bills the usage. A local model costs nothing but only suits small orders.',
        'Open the work order, select the saved version, choose whose key pays or the local model, enter a cost limit if a key pays and choose “Start agent”.',
      ],
    ),
    de: (
      title: 'Auftrag von einem Agenten erledigen lassen',
      body: [
        'Claude Code kann einen gespeicherten Arbeitsauftrag in einem abgeschotteten Container ausführen. Du bekommst einen geprüften Branch, den du selbst kontrollierst. Gemergt wird nichts.',
        'Die Funktion ist standardmäßig aus. Sie braucht die Docker-Installation mit der zusätzlichen Agenten-Datei, ein Administratorkonto und entweder einen Anthropic-API-Schlüssel oder ein lokales Modell. Verbinde deinen eigenen Schlüssel unter Mein Konto → Profil oder nutze den des Servers. Die Nutzung rechnet Anthropic ab. Ein lokales Modell kostet nichts, eignet sich aber nur für kleine Aufträge.',
        'Öffne den Arbeitsauftrag, wähle die gespeicherte Version und wessen Schlüssel bezahlt oder das lokale Modell. Trage bei einem Schlüssel ein Kostenlimit ein und wähle „Agent starten“.',
      ],
    ),
  ),
  (
    topic: 'Check and run',
    doc: 'delivery/monitoring',
    en: (
      title: 'Check projects on a schedule',
      body: [
        'Projects → Monitoring runs analysis and tests of a connected project regularly. Nothing runs until you activate a schedule.',
        'On the web, the server needs permission to run Flutter: start it with FACTORY_WEB_TOOLS=1. In Docker, add the Flutter container instead.',
        'Checks run the code of the project. Only use projects you trust.',
      ],
    ),
    de: (
      title: 'Projekte nach Zeitplan prüfen',
      body: [
        'Projekte → Überwachung führt Analyse und Tests eines verbundenen Projekts regelmäßig aus. Bis du einen Zeitplan aktivierst, läuft nichts.',
        'Im Web braucht der Server die Erlaubnis, Flutter auszuführen: Starte ihn mit FACTORY_WEB_TOOLS=1. In Docker ergänzt du stattdessen den Flutter-Container.',
        'Prüfungen führen den Code des Projekts aus. Verwende nur Projekte, denen du vertraust.',
      ],
    ),
  ),
  (
    topic: 'Check and run',
    doc: 'status',
    en: (
      title: 'Read the system status',
      body: [
        'The page /status shows for each component how many checks succeeded per day. It works without signing in.',
        'Grey means that nothing was measured on that day. It is not a failure. A new installation starts with an empty history.',
        'While Software Factory is switched off, it cannot measure its own outage.',
      ],
    ),
    de: (
      title: 'Systemstatus lesen',
      body: [
        'Die Seite /status zeigt für jede Komponente, wie viele Prüfungen pro Tag erfolgreich waren. Sie funktioniert ohne Anmeldung.',
        'Grau heißt, dass an diesem Tag nicht gemessen wurde. Das ist kein Ausfall. Eine neue Installation beginnt mit leerem Verlauf.',
        'Solange die Software Factory ausgeschaltet ist, kann sie ihren eigenen Ausfall nicht messen.',
      ],
    ),
  ),
  (
    topic: 'Check and run',
    doc: 'projects/board-backups',
    en: (
      title: 'Back up the board',
      body: [
        'Projects → Backups creates a backup of tasks, comments, accounts and orders. “Prepare trial” tests a backup in a temporary copy without touching the board.',
        'Keep the .sqlite3 file and its .sha256 file together in a protected place, because they contain account data.',
        'Project folders, keys and run reports are not included. Back them up separately.',
      ],
    ),
    de: (
      title: 'Board sichern',
      body: [
        'Projekte → Backups sichert Aufgaben, Kommentare, Konten und Aufträge. „Probelauf vorbereiten“ testet ein Backup in einer temporären Kopie, ohne das Board zu berühren.',
        'Bewahre die .sqlite3-Datei und ihre .sha256-Datei zusammen an einem geschützten Ort auf, denn sie enthalten Kontodaten.',
        'Projektordner, Schlüssel und Laufberichte sind nicht enthalten. Sichere sie getrennt.',
      ],
    ),
  ),
  (
    topic: 'Check and run',
    doc: 'automation/n8n',
    en: (
      title: 'Connect n8n',
      body: [
        'Open Projects → Automation, choose the project and select “Create key”. The key is shown only once.',
        'In n8n, create a Header Auth credential with the name X-Factory-Automation and the key as its value. Every project has its own key.',
        'HTTP 403 usually means a wrong key or a project that is not allowed. The page shows rejected calls.',
      ],
    ),
    de: (
      title: 'n8n verbinden',
      body: [
        'Öffne Projekte → Automatisierung, wähle das Projekt und dann „Schlüssel erstellen“. Der Schlüssel wird nur einmal angezeigt.',
        'Lege in n8n Zugangsdaten vom Typ Header Auth an. Der Name ist X-Factory-Automation, der Wert ist der Schlüssel. Jedes Projekt hat einen eigenen Schlüssel.',
        'HTTP 403 bedeutet meist einen falschen Schlüssel oder ein nicht freigegebenes Projekt. Die Seite zeigt abgelehnte Aufrufe.',
      ],
    ),
  ),
  (
    topic: 'Solve problems',
    doc: 'projects/github-login',
    en: (
      title: 'A repository is missing',
      body: [
        'Open Projects → GitHub-Sync and repeat the scan. Only Flutter projects appear, and forks are left out.',
        'The repository must belong to you or to an organization in which you can write to it.',
        'For private repositories, install the GitHub App and select them there.',
      ],
    ),
    de: (
      title: 'Ein Repository fehlt',
      body: [
        'Öffne Projekte → GitHub-Sync und wiederhole die Suche. Es erscheinen nur Flutter-Projekte, Forks sind ausgenommen.',
        'Das Repository muss dir gehören oder einer Organisation, in der du darauf schreiben darfst.',
        'Für private Repositories installierst du die GitHub App und wählst sie dort aus.',
      ],
    ),
  ),
  (
    topic: 'Solve problems',
    doc: 'projects/project-overview',
    en: (
      title: 'Flutter checks do not start',
      body: [
        'The Docker image contains no Flutter. Add the Flutter container with compose/compose.flutter.yaml and name both Compose files in every later command.',
        'Without Docker, Flutter must be on the PATH and the server must be started with FACTORY_WEB_TOOLS=1.',
        'A different repository, package or folder blocks the check. Compare the connection under Projects → Checkouts.',
      ],
    ),
    de: (
      title: 'Flutter-Prüfungen starten nicht',
      body: [
        'Das Docker-Image enthält kein Flutter. Ergänze den Flutter-Container mit compose/compose.flutter.yaml und nenne beide Compose-Dateien in jedem weiteren Befehl.',
        'Ohne Docker muss Flutter im PATH liegen und der Server mit FACTORY_WEB_TOOLS=1 gestartet sein.',
        'Ein anderes Repository, Paket oder ein anderer Ordner blockiert die Prüfung. Vergleiche die Verbindung unter Projekte → Checkouts.',
      ],
    ),
  ),
];
