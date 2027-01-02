import '../automation/anthropic_connection.dart';
import '../appearance/appearance.dart';
import '../automation/service_status.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show Clipboard, ClipboardData, TextInput;
import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';
import '../platform/native_hooks.dart' show openGithub;

typedef _Map = Map<String, dynamic>;
typedef _Request = Future<String> Function(String, String);
const roles = {
  'admin': 'Administrator',
  'operator': 'Operator',
  'developer': 'Developer',
  'viewer': 'Viewer',
};

Widget _panel(BuildContext context, List<Widget> children) => Container(
  padding: const EdgeInsets.all(20),
  margin: const EdgeInsets.only(bottom: 12),
  decoration: BoxDecoration(
    border: Border.all(color: context.colors.line),
    borderRadius: smallRadius,
    color: context.colors.panel,
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  ),
);

const _deviceUrl = 'https://github.com/login/device';
const _githubErrors = {
  'github-disabled': 'This account is deactivated.',
  'github-legacy': 'This profile already has a local account. Link it once in the terminal: access link-github NAME GITHUB_USER',
  'github-expired': 'The code has expired. Please start again.',
  'github-denied': 'GitHub sign-in was cancelled.',
  'github-client':
      'Check the GitHub client ID and enable device flow for the app.',
  'github-limited': 'GitHub limit reached. Try again later.',
  'github-network': 'GitHub is not reachable. Try again.',
};

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.setup,
    this.desktopSetup = false,
    this.github = false,
    this.open = openGithub,
    required this.request,
    required this.onLogin,
  });
  final bool setup;
  final bool github;
  final void Function(String) open;
  final bool desktopSetup;
  final _Request request;
  final Future<void> Function() onLogin;
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  String name = '', password = '', message = '';
  String repeat = "";
  bool get creating => widget.setup && widget.desktopSetup;
  final admin = TextEditingController(text: "admin");
  @override
  void dispose() {
    timer?.cancel();
    admin.dispose();
    super.dispose();
  }

  bool busy = false;
  String? flow, code;
  Timer? timer;

  void stopGithub([String next = '']) {
    timer?.cancel();
    setState(() {
      flow = code = null;
      message = next;
    });
  }

  Future<void> startGithub() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final result = jsonDecode(
        await widget.request('login', jsonEncode({'action': 'begin'})),
      );
      if (!mounted) return;
      if (result['flow'] is! String || result['code'] is! String) {
        message = _githubMessage(result['error']);
        return;
      }
      flow = result['flow'];
      code = result['code'];
      waitForGithub(result['interval']);
    } catch (_) {
      message = 'Servers not available.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _githubMessage(Object? error) =>
      _githubErrors[error] ?? 'GitHub sign-in failed. Please start again.';

  void waitForGithub(Object? seconds) {
    timer?.cancel();
    timer = Timer(Duration(seconds: seconds is int ? seconds : 5), pollGithub);
  }

  Future<void> pollGithub() async {
    final current = flow;
    if (current == null) return;
    try {
      final result = jsonDecode(
        await widget.request(
          'login',
          jsonEncode({'action': 'poll', 'flow': current}),
        ),
      );
      // Cancelling or starting again makes a late reply irrelevant.
      if (!mounted || flow != current) return;
      if (result['pending'] == true) {
        waitForGithub(result['interval']);
      } else if (result['sid'] is int) {
        stopGithub();
        await widget.onLogin();
      } else {
        stopGithub(_githubMessage(result['error']));
      }
    } catch (_) {
      if (mounted && flow == current) waitForGithub(5);
    }
  }

  List<Widget> _githubForm() => [
    if (code == null) ...[
      Text(
        context.tr(
          "Use your own GitHub account. Your Flutter projects are loaded automatically.",
        ),
      ),
      const SizedBox(height: 24),
      FilledButton.icon(
        onPressed: busy ? null : startGithub,
        icon: const Icon(Icons.login),
        label: Text(
          busy ? context.tr("Signing in …") : context.tr("Sign in with GitHub"),
        ),
      ),
    ] else ...[
      Text(context.tr("Enter this code on GitHub and confirm the access.")),
      const SizedBox(height: 12),
      SelectableText(
        code!,
        style: geist(28, mono: true, weight: 700, spacing: 2),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () => widget.open(_deviceUrl),
        child: Text(context.tr("Open GitHub")),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: code!)),
            child: Text(context.tr("Copy code")),
          ),
          TextButton(
            onPressed: stopGithub,
            child: Text(context.tr("Cancel sign-in")),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        context.tr("Waiting for your confirmation …"),
        style: geist(14, color: context.colors.muted),
      ),
    ],
    if (message.isNotEmpty) ...[
      const SizedBox(height: 12),
      liveMessage(
        context.tr(message),
        urgent: true,
        style: geist(14, color: context.colors.red),
      ),
    ],
  ];

  Future<void> submit() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      if (!widget.setup || creating) {
        if (creating &&
            (password.runes.length < 15 ||
                password.runes.length > 256 ||
                password != repeat)) {
          message = "Please use the same password 15 until 256 Enter the character twice.";
          return;
        }
        final result = jsonDecode(
          await widget.request(
            creating ? "setup" : "login",
            jsonEncode({
              'name': creating ? "admin" : name.trim(),
              'password': password,
            }),
          ),
        );
        if (result['sid'] == null) {
          message = result['error'] == 'limited'
              ? 'Too many attempts. Please wait for five minutes.'
              : 'Sign-in failed. Check your username and password.';
          return;
        }
        if (!mounted) return;
        // Finalize the browser's hidden form before switching to the board.
        TextInput.finishAutofillContext();
        password = repeat = '';
      }
      await widget.onLogin();
    } catch (_) {
      message = 'Servers not available.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AutofillGroup(
    onDisposeAction: AutofillContextAction.cancel,
    child: _screen(),
  );

  Widget _screen() => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: gold,
                        borderRadius: smallRadius,
                      ),
                      child: const Icon(Icons.layers_outlined),
                    ),
                    Text(
                      'SoftwareFactory',
                      style: geist(21, weight: 700, mono: true, spacing: -1),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const AppearanceControls(),
                const SizedBox(height: 20),
                _panel(context, [
                  label(
                    widget.desktopSetup
                        ? "Dashboard   /   Windows"
                        : "Dashboard   /   Web",
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.setup && !widget.github
                        ? context.tr("Set up your first account")
                        : context.tr("Sign in"),
                    style: geist(36, weight: 700, spacing: -1.5),
                  ),
                  const SizedBox(height: 16),
                  if (widget.github)
                    ..._githubForm()
                  else ...[
                    if (widget.desktopSetup) ...[
                      Text(
                        context.tr(
                          "Windows · Local board, backups and project audits. Check SDK and access rights after registration.",
                        ),
                      ),
                      if (creating)
                        Text(
                          context.tr(
                            "Create your local account. The overview then leads you to the first order.",
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    if (widget.setup && !creating) ...[
                      Text(
                        context.tr(
                          "Create the first administrator in the terminal on the server.",
                        ),
                      ),
                      const SizedBox(height: 12),
                      SelectableText(
                        'dart run packages/factory_server/bin/factory_server.dart access init-admin admin',
                        style: geist(14, mono: true),
                      ),
                    ] else ...[
                      TextField(
                        readOnly: creating,
                        autofillHints: const [AutofillHints.username],
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: context.tr("Username"),
                        ),
                        onChanged: (v) => name = v,
                        controller: creating ? admin : null,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        autofillHints: const [AutofillHints.password],
                        obscureText: true,
                        enableSuggestions: false,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: context.tr("Password"),
                        ),
                        onChanged: (v) => password = v,
                        onSubmitted: creating ? null : (_) => submit(),
                      ),
                      if (creating) ...[
                        const SizedBox(height: 12),
                        TextField(
                          obscureText: true,
                          enableSuggestions: false,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: context.tr("Repeat the password"),
                            helperText: context.tr("15 to 256 characters"),
                          ),
                          onChanged: (v) => repeat = v,
                          onSubmitted: (_) => submit(),
                        ),
                      ],
                    ],
                    if (message.isNotEmpty)
                      liveMessage(
                        context.tr(message),
                        urgent: true,
                        style: geist(14, color: context.colors.red),
                      ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(
                        creating
                            ? context.tr("Create account and sign in")
                            : widget.setup
                            ? context.tr("Check again")
                            : busy
                            ? context.tr("Signing in …")
                            : context.tr("Open dashboard"),
                      ),
                    ),
                  ],
                ]),
                Text(
                  widget.github
                      ? context.tr("GitHub sign-in · Software Factory")
                      : context.tr("Local sign-in · Software Factory"),
                  style: geist(13, color: context.colors.muted),
                ),
                const StatusLink(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class AccountScreen extends StatefulWidget {
  final VoidCallback? onSignedOut;
  const AccountScreen({
    this.onSignedOut,
    super.key,
    required this.request,
    required this.projects,
  });
  final _Request request;
  final List<_Map> projects;
  @override
  State<AccountScreen> createState() => _AccountState();
}

class _AccountState extends State<AccountScreen> {
  _Map? data;
  bool busy = false;
  String page = 'Profile', error = '';
  @override
  void initState() {
    super.initState();
    send('list');
  }

  Future<void> send(String action, [_Map fields = const {}]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    final onSignedOut = widget.onSignedOut;
    try {
      final result = jsonDecode(
        await widget.request(
          'account',
          jsonEncode({'action': action, ...fields}),
        ),
      ) as _Map;
      if (result['signedOut'] == true) {
        if (onSignedOut != null) {
          onSignedOut();
        } else if (mounted) {
          Navigator.pop(context);
        }
        return;
      }
      if (!mounted) return;
      if (result['user'] == null) {
        error = 'Amendment rejected. Please check details and eligibility.';
      } else {
        data = result;
      }
    } catch (_) {
      error = 'Account not available. Please reload.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(String action, [_Map? account]) async {
    final fields = await showDialog<_Map>(
      context: context,
      builder: (_) => _Form(
        action: action,
        account: account,
        projects: widget.projects,
        github: data?['signIn'] == 'github',
      ),
    );
    if (fields != null && mounted) await send(action, fields);
  }

  String date(int time) => DateTime.fromMillisecondsSinceEpoch(
    time * 1000,
    isUtc: true,
  ).toString().substring(0, 16);
  @override
  Widget build(BuildContext context) {
    final me = data?['user'];
    final admin = me?['role'] == 'admin';
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr("My account")),
        actions: [
          IconButton(
            tooltip: context.tr("Update account"),
            onPressed: busy ? null : () => send('list'),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: context.tr("Sign out"),
            onPressed: busy ? null : () => send('logout'),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error != '')
                liveMessage(
                  context.tr(error),
                  urgent: true,
                  style: geist(15, color: context.colors.red),
                ),
              if (me != null) ...[
                label("Software Factory   /   ${me['name']}"),
                const SizedBox(height: 12),
                Text(
                  context.tr(page),
                  style: geist(36, weight: 700, spacing: -1.5),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final s in [
                      'Profile',
                      'Meetings',
                      if (admin) ...['User', 'Audit-Log'],
                    ])
                      ChoiceChip(
                        label: Text(context.tr(s)),
                        selected: page == s,
                        onSelected: (_) => setState(() => page = s),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                if (page == 'Profile') ...[
                  _panel(context, [
                    Text(me['display'], style: geist(22, weight: 650)),
                    Text(
                      context.tr(roles[me['role']]!),
                      style: geist(14, color: context.colors.muted),
                    ),
                    if (me['github'] != null)
                      Text(
                        "GitHub · @${me['github']}",
                        style: geist(14, color: context.colors.muted),
                      ),
                    const SizedBox(height: 14),
                    Text(
                      admin
                          ? context.tr("All projects")
                          : context.tr("Projects · {0}", [
                              me['projects'].isEmpty
                                  ? context.tr("None")
                                  : me['projects'].join(', '),
                            ]),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: busy ? null : () => edit('profile', me),
                          child: Text(context.tr("Change the display name")),
                        ),
                        if (me['github'] == null)
                          OutlinedButton(
                            onPressed: busy ? null : () => edit('password'),
                            child: Text(context.tr("Change the password")),
                          ),
                        FilledButton(
                          onPressed: busy ? null : () => send('logout'),
                          child: Text(context.tr("Sign out")),
                        ),
                      ],
                    ),
                  ]),
                  AnthropicConnectionPanel(request: widget.request),
                ],
                if (page == 'Meetings')
                  for (final row in data!['sessions'])
                    _panel(context, [
                      Text(
                        "${row['name']} · #${row['id']}${row['id'] == me['sid'] ? context.tr(" · This session") : ''}",
                        style: geist(17, weight: 600),
                      ),
                      Text(
                        context.tr("UTC · {0} until {1}", [
                          date(row['created']),
                          date(row['expires']),
                        ]),
                        style: geist(13, color: context.colors.muted),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: busy
                              ? null
                              : () => send('revoke', {'sid': row['id']}),
                          child: Text(context.tr("End of session")),
                        ),
                      ),
                    ]),
                if (page == 'User' && admin) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: busy ? null : () => edit('create'),
                      icon: const Icon(Icons.add),
                      label: Text(context.tr("Create Users")),
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final row in data!['users'])
                    _panel(context, [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        children: [
                          Text(
                            "${row['display']} · @${row['name']}",
                            style: geist(18, weight: 650),
                          ),
                          Text(
                            row['enabled']
                                ? context.tr(roles[row['role']]!)
                                : context.tr("Deactivated"),
                            style: geist(
                              14,
                              weight: 600,
                              color: row['enabled']
                                  ? context.colors.green
                                  : context.colors.red,
                            ),
                          ),
                          if (row['name'] != me['name'])
                            OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : () => edit('update', row),
                              child: Text(context.tr("Edit")),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        row['role'] == 'admin'
                            ? context.tr("All projects")
                            : row['projects'].isEmpty
                            ? context.tr("No projects")
                            : row['projects'].join(' · '),
                        style: geist(14, color: context.colors.muted),
                      ),
                    ]),
                ],
                if (page == 'Audit-Log' && admin) ...[
                  Text(context.tr("Latest 100 Events · UTC")),
                  const SizedBox(height: 12),
                  for (final row in data!['audit'])
                    _panel(context, [
                      Text(
                        "${row['actor']} · ${row['action']} · ${row['target']}",
                        style: geist(15, weight: 600),
                      ),
                      Text(
                        row['created'],
                        style: geist(
                          13,
                          color: context.colors.muted,
                          mono: true,
                        ),
                      ),
                    ]),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Form extends StatefulWidget {
  const _Form({
    required this.action,
    required this.account,
    required this.projects,
    required this.github,
  });
  final bool github;
  final String action;
  final _Map? account;
  final List<_Map> projects;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late String name = widget.account?['name'] ?? '',
      role = widget.account?['role'] ?? 'viewer',
      display = widget.account?['display'] ?? '';
  late bool enabled = widget.account?['enabled'] ?? true;
  late final keys = widget.projects
      .map((p) => p['key'] as String)
      .where((k) => widget.account?['projects']?.contains(k) == true)
      .toSet();
  String password = '', old = '', confirm = '';
  late final String linked = widget.account?['github'] ?? '';
  late String github = linked;
  Widget field(
    String title,
    ValueChanged<String> change, {
    bool secret = false,
    String initial = '',
  }) => TextFormField(
    initialValue: initial,
    obscureText: secret,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(labelText: title),
    onChanged: (v) => setState(() => change(v)),
  );
  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    final user = action == 'create' || action == 'update';
    final valid = action == 'profile'
        ? display.trim().isNotEmpty && display.trim().runes.length <= 60
        : user && widget.github
        ? RegExp(r'^[a-z][a-z0-9._-]{2,39}$').hasMatch(name) &&
              (github.trim().isEmpty && action == 'update' && linked.isEmpty ||
                  RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}$')
                      .hasMatch(github.trim()))
        : (action == 'update' && password.isEmpty && confirm.isEmpty ||
                  password.runes.length >= 15 &&
                      password.runes.length <= 256 &&
                      password == confirm) &&
              (user
                  ? RegExp(r'^[a-z][a-z0-9._-]{2,39}$').hasMatch(name)
                  : old.isNotEmpty);
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 24),
      title: Text(switch (action) {
        'profile' => context.tr("Change the display name"),
        'password' => context.tr("Change the password"),
        'create' => context.tr("Create Users"),
        _ => context.tr("Edit @{0}", [name]),
      }),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (action == 'profile')
                field(
                  context.tr("Display name"),
                  (v) => display = v,
                  initial: display,
                ),
              if (action == 'create') ...[
                field(context.tr("Username"), (v) => name = v),
                Text(
                  context.tr(
                    "Use 3–40 characters. Start with a lowercase letter and use only a–z, 0–9, periods, hyphens and underscores.",
                  ),
                ),
              ],
              if (user) ...[
                DropdownButton<String>(
                  value: role,
                  isExpanded: true,
                  items: [
                    for (final e in roles.entries)
                      DropdownMenuItem(
                        value: e.key,
                        child: Text(context.tr(e.value)),
                      ),
                  ],
                  onChanged: (v) => setState(() => role = v!),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr("Active account")),
                  value: enabled,
                  onChanged: (v) => setState(() => enabled = v),
                ),
                if (role == 'admin')
                  Text(context.tr("Access to all projects and accounts."))
                else if (widget.github)
                  Text(
                    context.tr(
                      "Projects come from the Flutter repositories of this GitHub account.",
                    ),
                  )
                else ...[
                  label(context.tr("Projects")),
                  for (final p in widget.projects)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(p['key']),
                      value: keys.contains(p['key']),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          keys.add(p['key']);
                        } else {
                          keys.remove(p['key']);
                        }
                      }),
                    ),
                ],
              ],
              if (action == 'password')
                field(
                  context.tr("Previous password"),
                  (v) => old = v,
                  secret: true,
                ),
              if (user && widget.github)
                field(
                  context.tr("GitHub username"),
                  (v) => github = v,
                  initial: github,
                )
              else if (action != 'profile') ...[
                field(
                  action == 'update'
                      ? context.tr("New password (optional))")
                      : context.tr("New password"),
                  (v) => password = v,
                  secret: true,
                ),
                field(
                  context.tr("Repeat the password"),
                  (v) => confirm = v,
                  secret: true,
                ),
                Text(context.tr("15–256 Characters.")),
                if (action != 'create')
                  Text(context.tr("Save ends all sessions of this account.")),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr("Cancel")),
        ),
        FilledButton(
          onPressed: !valid
              ? null
              : () => Navigator.pop(context, <String, dynamic>{
                  if (user) ...{
                    'name': name,
                    'role': role,
                    'enabled': enabled,
                    'projects': keys.toList(),
                  },
                  if (action == 'profile') 'display': display,
                  if (action == 'password') 'old': old,
                  if (password != '') 'password': password,
                  if (user && widget.github && github.trim() != linked)
                    'github': github.trim(),
                }),
          child: Text(context.tr("Save")),
        ),
      ],
    );
  }
}
