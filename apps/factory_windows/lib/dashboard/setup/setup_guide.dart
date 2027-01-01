import 'package:material_ui/material_ui.dart';

import '../appearance/design.dart';

typedef _Map = Map<String, dynamic>;

/// Leads an administrator from the sign-in to the first order. The server
/// reports what exists, so every step reflects the real state.
class SetupGuidePanel extends StatelessWidget {
  const SetupGuidePanel({
    super.key,
    required this.guide,
    required this.user,
    required this.firstRun,
    required this.hasProjects,
    required this.name,
    required this.onChecks,
    required this.onTasks,
    required this.onSetup,
    required this.onHide,
    this.syncing = false,
    this.onConnect,
    this.onSync,
  });
  final _Map guide;
  final String user, firstRun;

  /// Display name of the connected project.
  final String name;
  final bool hasProjects, syncing;

  /// Null while the folders are already on screen.
  final VoidCallback? onConnect;

  /// Only available with GitHub sign-in.
  final VoidCallback? onSync;
  final VoidCallback onChecks, onTasks, onSetup, onHide;

  @override
  Widget build(BuildContext context) {
    final check = guide['check'] as _Map?;
    final connected = guide['project'] != null;
    final checked = check?['complete'] == true;
    final running = guide['running'] == true;
    final order = firstRun == 'order';
    // The Docker image cannot check, so the guide goes on to the order.
    final checks = guide['flutter'] != false;
    Widget text(String value, [List<Object?> args = const []]) => Text(
      context.tr(value, args),
      style: geist(14, color: context.colors.muted, height: 1.5),
    );
    Widget action(String value, VoidCallback onPressed) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: FilledButton(onPressed: onPressed, child: Text(context.tr(value))),
    );

    Widget command(String value) => Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.line),
        borderRadius: smallRadius,
      ),
      child: SelectableText(value, style: geist(13, mono: true)),
    );

    List<Widget> connect() {
      if (!hasProjects && syncing)
        return [text("Your GitHub projects are being loaded.")];
      if (!hasProjects && onSync != null)
        return [
          text(
            "No Flutter projects were found in your GitHub account. Check that the GitHub App may access your repositories, then synchronize again.",
          ),
          action("Open GitHub Sync", onSync!),
        ];
      if (onConnect == null)
        return [
          text(
            "Select Scan folders if the project is already on this computer. Otherwise select Clone project.",
          ),
        ];
      return [
        text(
          "Choose the folder of a Flutter project, or fetch a project from GitHub.",
        ),
        action("Connect project", onConnect!),
      ];
    }

    List<Widget> run() => [
      if (guide['tools'] != true) ...[
        if (guide['container'] == true)
          text(
            "Checks run code from the project, so they are off by default. If you trust {0}, set FACTORY_WEB_TOOLS to 1 for the dashboard service in your Compose file and recreate the container.",
            [name],
          )
        else ...[
          text(
            "Checks run code from the project, so they are off by default. If you trust {0}, stop the server and restart it with this command. Add the options you normally use.",
            [name],
          ),
          command('${guide['command']}'),
        ],
      ] else if (guide['directory'] == null) ...[
        text(
          "The folder of {0} cannot be read. Check whether it was moved or connect the project again.",
          [name],
        ),
        if (onConnect != null) action("Open Checkouts", onConnect!),
      ] else if (guide['packages'] != true) ...[
        if (guide['install'] case final String install) ...[
          text(
            "{0} still needs its packages. Run this command on the computer with Docker, then reload this page.",
            [name],
          ),
          command(install),
        ] else ...[
          text(
            "{0} still needs its packages. Run this command in {1}, then reload this page.",
            [name, guide['directory']],
          ),
          command('flutter pub get'),
        ],
      ] else if (running) ...[
        text("The check of {0} is running.", [name]),
        action("Show check", onChecks),
      ] else if (check != null) ...[
        text(
          "The check of {0} could not finish. Open it to read the message, then check again.",
          [name],
        ),
        action("Check again", onChecks),
      ] else ...[
        text(
          "Open the checks for {0} and select flutter analyze. It looks for mistakes and does not change your code.",
          [name],
        ),
        action("Open checks", onChecks),
      ],
    ];

    List<Widget> result() => [
      text(
        check!['status'] == 'passed'
            ? check['mode'] == 'analyze'
                  ? "Passed. flutter analyze found no problems in {0}. This does not replace tests. Next, write down what you want to change as a task."
                  : "Passed. All tests of {0} were successful. Next, write down what you want to change as a task."
            : "The check worked and found problems in {0}. That is normal for a real project. Open the result to see the file and line of each finding. You can create a task from it.",
        [name],
      ),
      Wrap(
        spacing: 8,
        children: [
          action("Open result", onChecks),
          if (check['status'] == 'passed') action("Create task", onTasks),
        ],
      ),
    ];

    final steps = [
      (context.tr("Signed in as {0}", [user]), true, const <Widget>[]),
      (
        connected
            ? context.tr("{0} is connected", [name])
            : context.tr("Connect a project"),
        connected,
        connect(),
      ),
      if (checks) ...[
        (
          context.tr("Run the first check"),
          connected && checked,
          connected ? run() : const <Widget>[],
        ),
        (
          context.tr("Understand the result"),
          connected && checked && order,
          connected && checked ? result() : const <Widget>[],
        ),
      ],
      (
        context.tr("Create the first order"),
        false,
        [
          if (!checks)
            text(
              "This Docker image has no Flutter and cannot run checks. If you trust your projects, add compose/compose.flutter.yaml when you start Docker Compose. Flutter then runs in its own container.",
            ),
          if (!checks && !order)
            text(
              "Write down what you want to change as a task. Then open its factory job.",
            )
          else
            text(
              "Open the factory job on an open card. Enter the issue number, goal, scope, acceptance criteria, limits and tests. Check the draft before release.",
            ),
          action(!checks && !order ? "Create task" : "Open tasks", onTasks),
        ],
      ),
    ];
    final current = steps.indexWhere((step) => !step.$2);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        color: context.colors.panel,
        borderRadius: smallRadius,
        border: Border.all(color: context.colors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label(context.tr("Step {0} of {1}", [current + 1, steps.length])),
          const SizedBox(height: 8),
          Semantics(
            header: true,
            headingLevel: 2,
            child: Text(
              context.tr("Set up Software Factory"),
              style: geist(21, weight: 700),
            ),
          ),
          const SizedBox(height: 8),
          for (final (i, (title, done, body)) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    done
                        ? Icons.check_circle
                        : i == current
                        ? Icons.arrow_circle_right_outlined
                        : Icons.circle_outlined,
                    size: 21,
                    color: done
                        ? context.colors.green
                        : i == current
                        ? context.colors.ink
                        : context.colors.muted,
                    semanticLabel: context.tr(
                      done
                          ? "Done"
                          : i == current
                          ? "Current step"
                          : "Open",
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: geist(
                            15,
                            weight: i == current ? 700 : 500,
                            color: i == current || done
                                ? context.colors.ink
                                : context.colors.muted,
                          ),
                        ),
                        // An open card can become an order at any time.
                        if (i == current || i == steps.length - 1 && order) ...[
                          const SizedBox(height: 4),
                          ...body,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: onSetup,
                child: Text(context.tr("Check setup")),
              ),
              TextButton(
                onPressed: onHide,
                child: Text(context.tr("Hide guide")),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
