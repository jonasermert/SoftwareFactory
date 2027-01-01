// Regenerate the bilingual UML figures with dart tools/docs/readme_uml.dart.
// Use --check to verify committed output. No fonts or external renderers needed.
import 'dart:convert';
import 'dart:io';

const ink = '#1c2028',
    dim = '#475263',
    edge = '#526175',
    orange = '#b64505',
    tint = '#fff2e4',
    paper = '#ffffff',
    grey = '#f2f5f8',
    border = '#cad2dc',
    teal = '#00655f',
    mint = '#e5f7f3';
const xml = HtmlEscape(HtmlEscapeMode.element);

class Figure {
  Figure(this.de);
  final bool de;
  final out = StringBuffer();
  String tr(String en, String german) => de ? german : en;
  void path(
    String d, {
    String color = edge,
    String fill = 'none',
    bool dashed = false,
    String tip = '',
    int width = 2,
  }) {
    out.writeln(
      '<path d="$d" stroke="$color" stroke-width="$width" fill="$fill"'
      '${dashed ? ' stroke-dasharray="7 5"' : ''}${tip.isEmpty ? '' : ' marker-end="url(#$tip)"'}/>',
    );
  }

  void rect(
    int x,
    int y,
    int w,
    int h, {
    String fill = paper,
    String stroke = edge,
    int r = 0,
  }) {
    out.writeln(
      '<rect x="$x" y="$y" width="$w" height="$h" rx="$r" fill="$fill" stroke="$stroke" stroke-width="1.7"/>',
    );
  }

  void circle(int x, int y, int r, {String fill = paper, String stroke = ink}) {
    out.writeln(
      '<circle cx="$x" cy="$y" r="$r" fill="$fill" stroke="$stroke" stroke-width="2"/>',
    );
  }

  void text(
    int x,
    int y,
    String label, {
    String color = ink,
    int size = 17,
    bool bold = false,
    bool left = false,
    bool underline = false,
  }) {
    out.writeln(
      '<text x="$x" y="$y" text-anchor="${left ? 'start' : 'middle'}" font-size="$size" fill="$color" font-weight="${bold ? 700 : 400}"${underline ? ' text-decoration="underline"' : ''}>${xml.convert(label)}</text>',
    );
  }

  void box(
    int x,
    int y,
    int w,
    String label, {
    String fill = grey,
    int h = 54,
    int r = 0,
  }) {
    rect(x, y, w, h, fill: fill, r: r);
    text(x + w ~/ 2, y + h ~/ 2 + 6, label, bold: true);
  }

  void start(int x, int y) => circle(x, y, 9, fill: ink);
  void end(int x, int y) {
    circle(x, y, 14);
    start(x, y);
  }

  void arrow(String d) => path(d, tip: 'arrow');
  void dependency(String d) => path(d, tip: 'arrow', dashed: true);
  void diamond(int x, int y) =>
      path('M$x ${y - 15}l20 15 -20 15 -20 -15Z', fill: tint, color: orange);

  String render(int height, String kind, String title, void Function() draw) {
    final h = height + 58;
    out.writeln(
      '''<svg xmlns="http://www.w3.org/2000/svg" width="880" height="$h" viewBox="0 0 880 $h" role="img" aria-labelledby="name" font-family="Arial, Liberation Sans, sans-serif">
<title id="name">${xml.convert('$kind · $title')}</title>
<defs>
<marker id="arrow" markerWidth="10" markerHeight="10" refX="9" refY="5" orient="auto"><path d="M1 1L9 5 1 9" fill="none" stroke="$edge" stroke-width="1.3"/></marker>
<marker id="extension" markerWidth="12" markerHeight="12" refX="11" refY="6" orient="auto"><path d="M1 1L11 6 1 11Z" fill="$ink"/></marker>
</defs>''',
    );
    rect(1, 1, 878, h - 2, stroke: border, r: 12);
    rect(18, 14, 7, 28, fill: '#ff862e', stroke: 'none', r: 3);
    text(38, 35, title, bold: true, size: 21, left: true);
    text(697, 34, 'UML  /  $kind', size: 15, color: orange, bold: true);
    path('M1 57H879', color: border, width: 1);
    out.writeln('<g transform="translate(0 58)">');
    draw();
    out.writeln('</g></svg>');
    return out.toString();
  }

  void objects() {
    void instance(
      int x,
      int y,
      int w,
      String name,
      String value, {
      bool shared = false,
    }) {
      rect(x, y, w, 82, fill: shared ? mint : grey);
      text(x + w ~/ 2, y + 26, name, underline: true, bold: true);
      path('M$x ${y + 39}h$w', color: border);
      text(x + w ~/ 2, y + 66, value, size: 16);
    }

    instance(283, 18, 314, 'app : Dashboard', 'desktopMode = false');
    instance(44, 144, 332, 'auth : Access', 'projects = {softwarefactory}');
    instance(504, 144, 332, 'tasks : TaskBoard', 'unavailable = {}');
    instance(
      250,
      278,
      380,
      'store : BoardStore',
      'file = /data/board.sqlite3',
      shared: true,
    );
    path(
      'M330 100V121H210V144 M550 100V121H670V144 M210 226V319H250 M670 226V319H630',
    );
    text(148, 127, 'access', color: dim);
    text(730, 127, 'board', color: dim);
    for (final x in [210, 670]) {
      text(x + 24, 270, 'db', color: teal, bold: true);
    }
  }

  void packages() {
    void folder(int x, int y, String label, {bool core = false}) {
      final color = core ? mint : grey;
      path('M$x ${y + 14}v-14h68l14 14h136v52H${x}Z', fill: color);
      path('M$x ${y + 14}h218');
      text(x + 109, y + 46, label, bold: true);
    }

    folder(35, 23, 'factory_browser');
    folder(35, 154, 'factory_server');
    folder(330, 154, 'factory_quality');
    folder(625, 154, 'softwarefactory_cli');
    folder(35, 285, 'factory_reports');
    folder(330, 285, 'factory_core', core: true);
    dependency('M144 89V154');
    dependency('M253 56H573V322H548');
    dependency('M253 184H330');
    dependency('M144 220V285');
    dependency('M253 211L330 286');
    dependency('M253 324H330');
    dependency('M439 220V285');
    dependency('M625 186H548');
    dependency('M734 220V383H439V351');
  }

  void components() {
    void component(int x, int y, int w, String name, {String fill = grey}) {
      rect(x, y, w, 66, fill: fill);
      rect(x + w - 33, y + 10, 22, 28);
      for (final offset in [15, 26]) {
        rect(x + w - 38, y + offset, 11, 6, fill: tint);
      }
      text(x + w ~/ 2 - 11, y + 40, name, bold: true);
    }

    component(32, 22, 236, 'Flutter Web');
    component(322, 22, 236, 'n8n');
    component(612, 22, 236, 'Flutter Windows');
    component(32, 163, 526, 'Shelf · Dashboard.handler', fill: mint);
    component(612, 163, 236, 'DesktopSession', fill: tint);
    dependency('M150 88V163');
    dependency('M440 88V163');
    dependency('M730 88V163');
    for (final x in [150, 440, 730]) {
      rect(x - 100, 110, 200, 25, stroke: 'none');
    }
    text(150, 129, 'HTTP · /api', color: dim);
    text(440, 129, 'POST · /api/n8n/*', color: dim);
    text(730, 129, tr('Private JSON pipe', 'Private JSON-Pipe'), color: dim);
    dependency('M612 196H558');
    component(32, 304, 236, 'Drift / SQLite');
    component(322, 304, 236, 'factory_quality');
    component(612, 304, 236, 'Dart CLI');
    dependency('M150 229V304');
    dependency('M440 229V304');
    dependency('M612 337H558');
    for (final x in [150, 440]) {
      rect(x - 80, 253, 160, 25, stroke: 'none');
    }
    text(150, 272, 'BoardStore', color: dim);
    text(440, 272, tr('Checks', 'Prüfungen'), color: dim);
  }

  void composite() {
    rect(80, 38, 720, 286, fill: grey);
    text(106, 70, 'Dashboard', bold: true, left: true, size: 20);
    path('M80 86H800', color: border);
    box(145, 133, 204, 'access : Access', fill: mint);
    box(145, 234, 204, 'board : TaskBoard', fill: mint);
    box(501, 182, 239, 'db : BoardStore', fill: tint);
    path(
      'M80 160H145 M80 261H145 M349 160H423V196H501 M349 261H423V222H501 M740 209H800',
    );
    for (final (x, y) in [(80, 160), (80, 261), (800, 209)]) {
      rect(x - 8, y - 8, 16, 16, fill: tint, stroke: orange);
    }
    text(101, 121, tr('Session', 'Sitzung'), color: dim, left: true);
    text(101, 223, '/api/tasks', color: dim, left: true);
    text(743, 167, 'SQLite', color: dim);
    text(244, 120, 'current()', size: 16);
    text(244, 223, 'change()', size: 16);
  }

  void deployment() {
    void node(int x, int y, int w, int h, String title) {
      path('M$x $y l14 -13 h$w l-14 13Z', fill: grey);
      path('M${x + w} $y l14 -13 v$h l-14 13Z', fill: '#e5e9ef');
      rect(x, y, w, h, fill: grey);
      text(x + w ~/ 2, y + 30, title, bold: true);
    }

    node(24, 103, 206, 172, tr('«device» Laptop', '«device» Notebook'));
    box(42, 164, 170, 'Browser');
    text(127, 250, '8765  ·  5678', color: dim);
    node(383, 38, 453, 302, '«device» Raspberry Pi · ARM64');
    path('M230 190H383');
    text(307, 175, 'SSH', bold: true);
    text(
      307,
      217,
      tr('Port forwarding', 'Portweiterleitung'),
      size: 15,
      color: dim,
    );
    for (final (y, name, asset) in [
      (88, 'dashboard', 'factory_server  +  Flutter Web'),
      (224, 'n8n', 'n8n  +  factory-*.json'),
    ]) {
      rect(410, y, 398, 96, fill: name == 'n8n' ? tint : mint);
      text(
        609,
        y + 29,
        '«executionEnvironment» Docker · $name',
        bold: true,
        size: 16,
      );
      rect(425, y + 44, 368, 38);
      text(609, y + 69, '«artifact» $asset', size: 16);
    }
    path('M608 184V224');
    text(625, 210, 'HTTP', left: true, size: 15, color: dim);
  }

  void profile() {
    rect(28, 18, 824, 305, fill: grey);
    text(50, 49, '«profile» SoftwareFactory', bold: true, left: true);
    box(300, 65, 280, '«metaclass» Operation', fill: paper);
    for (final (x, name, tag, rule) in [
      (63, 'HealthProbe', 'method : String = GET', '{ path = /api/health }'),
      (
        487,
        'ProjectJob',
        'method : String = POST',
        '{ path = /api/n8n/{job} }',
      ),
    ]) {
      rect(x, 183, 330, 116, fill: name == 'ProjectJob' ? tint : mint);
      text(x + 165, 210, '«stereotype» $name', bold: true);
      path('M$x 223h330', color: border);
      text(x + 165, 249, tag);
      text(x + 165, 279, rule, color: dim);
    }
    path('M228 183V147H364V119', tip: 'extension', color: ink);
    path('M652 183V147H516V119', tip: 'extension', color: ink);
  }

  void useCases() {
    rect(221, 18, 438, 332, fill: grey);
    text(440, 50, 'Software Factory', bold: true, size: 19);
    void actor(int x, int y, String name) {
      circle(x, y, 13);
      path(
        'M$x ${y + 13}v43 M${x - 27} ${y + 29}h54 M${x - 23} ${y + 79}l23 -23 23 23',
        color: ink,
      );
      text(x, y + 105, name, bold: true);
    }

    actor(100, 85, 'Developer');
    actor(776, 85, 'Admin');
    actor(776, 230, 'n8n');
    path(
      'M127 114L280 105 M127 114L280 193 M749 114L600 105 M749 114L600 193 M749 259L600 286',
    );
    for (final (y, label) in [
      (105, tr('Edit a project task', 'Projektaufgabe bearbeiten')),
      (193, tr('Read the project board', 'Projektboard lesen')),
      (286, tr('Request suggestions', 'Vorschläge abrufen')),
    ]) {
      out.writeln(
        '<ellipse cx="440" cy="$y" rx="160" ry="33" fill="${y == 286 ? tint : mint}" stroke="$edge" stroke-width="2"/>',
      );
      text(440, y + 6, label, bold: true);
    }
  }

  void activity() {
    start(440, 19);
    arrow('M440 28V47');
    box(
      253,
      47,
      374,
      tr('Check revision and SDK versions', 'Commit und SDK-Versionen prüfen'),
      r: 18,
    );
    arrow('M440 101V123');
    diamond(440, 138);
    arrow('M460 138H714V181');
    text(
      621,
      122,
      tr('[preflight or mismatch]', '[Vorprüfung oder Abweichung]'),
      color: orange,
      size: 16,
    );
    box(
      583,
      181,
      262,
      tr('Return readiness', 'Bereitschaft melden'),
      fill: tint,
      r: 18,
    );
    arrow('M714 235V268');
    end(714, 282);
    arrow('M420 138H257V183');
    text(
      248,
      122,
      tr('[ready to run]', '[bereit zum Start]'),
      color: teal,
      size: 16,
    );
    box(
      55,
      183,
      404,
      tr(
        'Require separate SDK installations',
        'Getrennte SDK-Installationen verlangen',
      ),
      r: 18,
    );
    arrow('M257 237V268');
    rect(116, 268, 282, 7, fill: ink, stroke: ink);
    arrow('M144 275V309');
    arrow('M370 275V309');
    box(
      37,
      309,
      212,
      tr('Probe reference', 'Referenz prüfen'),
      fill: mint,
      r: 18,
    );
    box(
      266,
      309,
      212,
      tr('Probe candidate', 'Kandidat prüfen'),
      fill: mint,
      r: 18,
    );
    arrow('M144 363V398');
    arrow('M370 363V398');
    rect(116, 398, 282, 7, fill: ink, stroke: ink);
    arrow('M257 405V439');
    box(
      89,
      439,
      336,
      tr('Return base and target', 'base und target zurückgeben'),
      r: 18,
    );
    arrow('M425 466H540');
    end(554, 466);
    text(686, 355, '--parallel', size: 19, bold: true, color: teal);
    text(686, 383, 'Future.wait', color: dim);
  }

  void communication() {
    box(28, 41, 183, 'n8n');
    box(593, 41, 253, ': Dashboard', fill: mint);
    box(593, 230, 253, ': _Automation', fill: tint);
    box(28, 230, 183, ': TaskBoard');
    box(593, 367, 253, ': _Records');
    path('M211 68H593 M719 95V230 M211 257H593 M719 284V367');
    arrow('M235 55H571');
    arrow('M571 83H235');
    text(403, 41, '1   POST /api/n8n/agents', bold: true);
    text(
      403,
      108,
      tr('2   Reply with five fields', '2   Antwort mit fünf Feldern'),
      color: teal,
    );
    arrow('M698 110V214');
    text(585, 163, '1.1   trigger()', bold: true);
    arrow('M570 244H235');
    text(402, 230, '1.1.1   graph()', bold: true);
    arrow('M698 298V351');
    text(534, 330, '1.1.2   save(automationLast, …)', bold: true);
  }

  void overview() {
    void ref(int y, String label) {
      rect(226, y, 428, 62, fill: grey);
      path('M226 $y h65v17l-12 11h-53Z', fill: tint);
      text(255, y + 20, 'ref', size: 15, bold: true, color: orange);
      text(440, y + 42, label, bold: true);
    }

    start(440, 18);
    arrow('M440 27V49');
    diamond(440, 64);
    arrow('M440 79V102');
    out.writeln('<g transform="translate(0 48)">');
    ref(54, tr('Discuss scope in the draft PR', 'Umfang im PR-Entwurf klären'));
    arrow('M440 116V144');
    diamond(440, 159);
    arrow('M460 159H749V16H460');
    text(654, 146, tr('[approval missing]', '[Freigabe fehlt]'), color: orange);
    arrow('M440 174V198');
    diamond(440, 213);
    arrow('M440 228V248');
    out.writeln('<g transform="translate(0 28)">');
    text(
      225,
      193,
      tr('[commit approved]', '[Commit freigegeben]'),
      left: true,
      color: teal,
    );
    ref(
      220,
      tr('Implement and test the change', 'Änderung umsetzen und testen'),
    );
    arrow('M440 282V313');
    ref(
      313,
      tr('Review evidence for this commit', 'Nachweise zum Commit prüfen'),
    );
    arrow('M440 375V406');
    diamond(440, 421);
    arrow('M420 421H90V-12H420');
    text(243, 408, tr('[scope changed]', '[Umfang geändert]'), color: orange);
    arrow('M460 421H749V185H460');
    text(624, 408, tr('[repair]', '[Korrektur]'), color: orange);
    arrow('M440 436V480');
    text(455, 463, tr('[passed]', '[bestanden]'), color: teal, left: true);
    ref(
      480,
      tr('Request a human decision', 'Menschliche Entscheidung einholen'),
    );
    arrow('M440 542V566');
    end(440, 580);
    out.writeln('</g></g>');
  }

  void timing() {
    rect(184, 52, 450, 157, fill: mint, stroke: 'none');
    rect(634, 52, 214, 157, fill: tint, stroke: 'none');
    path('M184 52V229H850 M634 43V234', color: dim, dashed: true);
    path('M184 92H634V170H848', color: teal, width: 4);
    text(92, 99, tr('Valid', 'Gültig'), bold: true);
    text(92, 177, tr('Expired', 'Abgelaufen'), bold: true);
    text(409, 37, 'now < expires', color: teal, bold: true);
    text(739, 37, 'now ≥ expires', color: orange, bold: true);
    text(409, 143, tr('Read the board', 'Board abrufen'), bold: true);
    text(
      409,
      170,
      tr('Same expiry time', 'Ablaufzeit bleibt gleich'),
      color: dim,
    );
    text(739, 94, 'HTTP 401', bold: true, color: orange);
    text(739, 126, tr('Sign in again', 'Erneut anmelden'), color: dim);
    arrow('M184 229H850');
    for (final (x, label) in [(184, '0 h'), (409, '4 h'), (634, '8 h')]) {
      path('M$x 223v12');
      text(x, 259, label, bold: true);
    }
    text(184, 291, tr('Sign in', 'Anmelden'));
    text(634, 291, tr('Session expires', 'Sitzung endet'));
  }
}

void main(List<String> args) {
  if (args.isNotEmpty && !(args.length == 1 && args.single == '--check')) {
    throw ArgumentError('Usage: dart tools/docs/readme_uml.dart [--check]');
  }
  final root = File.fromUri(Platform.script).parent.parent.parent;
  final dir = Directory('${root.path}/docs/diagrams/uml');
  if (args.isEmpty) dir.createSync(recursive: true);
  for (final de in [false, true]) {
    void write(
      String key,
      int height,
      String kind,
      String title,
      void Function(Figure) draw,
    ) {
      final f = Figure(de);
      final file = File('${dir.path}/$key-${de ? "de" : "en"}.svg');
      final svg = f.render(height, kind, title, () => draw(f));
      if (args.isEmpty) {
        file.writeAsStringSync(svg);
      } else if (!file.existsSync() || file.readAsStringSync() != svg) {
        stderr.writeln('Regenerate ${file.path}');
        exitCode = 1;
      }
    }

    String t(String en, String german) => de ? german : en;
    write(
      'objects',
      380,
      t('Object', 'Objekt'),
      t('One board, one database', 'Ein Board, eine Datenbank'),
      (f) => f.objects(),
    );
    write(
      'packages',
      404,
      t('Package', 'Paket'),
      t('Workspace dependencies', 'Abhängigkeiten im Workspace'),
      (f) => f.packages(),
    );
    write(
      'components',
      395,
      t('Component', 'Komponente'),
      t('How clients reach the services', 'Wie Clients die Dienste erreichen'),
      (f) => f.components(),
    );
    write(
      'composite',
      351,
      t('Composite', 'Komposition'),
      t('Inside Dashboard', 'Im Dashboard'),
      (f) => f.composite(),
    );
    write(
      'deployment',
      369,
      t('Deployment', 'Verteilung'),
      t(
        'A local Raspberry Pi installation',
        'Lokale Installation auf dem Raspberry Pi',
      ),
      (f) => f.deployment(),
    );
    write(
      'profile',
      349,
      t('Profile', 'Profil'),
      t(
        'Two types of automation request',
        'Zwei Arten von Automatisierungsanfragen',
      ),
      (f) => f.profile(),
    );
    write(
      'use-cases',
      374,
      t('Use case', 'Anwendungsfall'),
      t('Working with a project board', 'Arbeit am Projektboard'),
      (f) => f.useCases(),
    );
    write(
      'activity',
      520,
      t('Activity', 'Aktivität'),
      t('Parallel SDK comparison', 'Paralleler SDK-Vergleich'),
      (f) => f.activity(),
    );
    write(
      'communication',
      444,
      t('Communication', 'Kommunikation'),
      t('A successful agents request', 'Erfolgreicher Aufruf von agents'),
      (f) => f.communication(),
    );
    write(
      'overview',
      688,
      t('Overview', 'Übersicht'),
      t('From factory-ready to review', 'Von factory-ready zum Review'),
      (f) => f.overview(),
    );
    write(
      'timing',
      319,
      t('Timing', 'Zeitverlauf'),
      t(
        'A session without early revocation',
        'Sitzung ohne vorzeitigen Widerruf',
      ),
      (f) => f.timing(),
    );
  }
}
