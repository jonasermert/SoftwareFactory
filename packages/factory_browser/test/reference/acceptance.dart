part of '../reference_contracts_test.dart';

void _acceptance() {
  browserCase(
    "Project search scopes the overview and clears the filter",
    () async {
      await login(page);
      await button(page, "Find project").click();
      await page
          .getByLabel("Project name or repository")
          .fill("softwarefactory");
      await page
          .getByRole("dialog")
          .getByRole("button", name: RegExp(r'jonasermert/softwarefactory'))
          .click();
      await expectLocator(page.getByLabel("Project", exact: true))
          .toHaveValue("softwarefactory");
      await button(page, "Find project").click();
      await button(page, "All projects").click();
      await expectLocator(page.getByLabel("Project", exact: true))
          .toHaveValue("");
    },
  );

  browserCase("Import acceptance evidence, reject invalid replacements and recheck after reload", () async {
    await login(page);
    await page.getByRole("navigation").getByText("Projects").click();
    await button(page, "Acceptance").click();
    await expectLocator(page.getByText("No report imported yet."))
        .toBeVisible();
    final upload = page.getByLabel("Import report");

    final report = {
      'schema': 'softwarefactory.web-acceptance.v1',
      'commit': 'f' * 40,
      'clean': true,
      'createdAt': '2026-12-19T13:00:00Z',
      'host': 'Linux x86_64',
      'tools': {
        for (final tool in [
          'python',
          'git',
          'node',
          'npm',
          'playwright',
          'docker',
          'buildx',
        ])
          tool: '1.0',
      },
      'checks': {
        for (final name in [
          'build',
          'http',
          'chromium',
          'firefox',
          'webkit',
          'amd64',
          'arm64',
        ])
          name: {
            'status': name == 'arm64' ? 'missing' : 'passed',
            'seconds': 1,
            'reason': 'Test',
          },
      },
    };
    await upload.setInputFiles(_upload(report));
    await expectLocator(page.getByText("Docker · ARM64")).toBeVisible();
    await expectLocator(page.getByText("Missing · 1 s")).toBeVisible();
    await expectLocator(page.getByText("Acceptance passed")).toHaveCount(0);
    page.onDialog.listen((d) => d.accept());
    await upload.setInputFiles(
      _upload({...report, "checks": <String, dynamic>{}}),
    );
    await expectLocator(page.getByRole("alert"))
        .toContainText("Invalid acceptance report");
    await page.reload();
    await page.getByRole("navigation").getByText("Projects").click();
    await button(page, "Acceptance").click();
    await expectLocator(page.getByText("Missing · 1 s")).toBeVisible();
  });

  browserCase(
    "Setup distinguishes server and browser and only exports diagnostic codes",
    () async {
      await page.setViewportSize(390, 844);
      await login(page);
      await page.getByRole("navigation").getByText("Projects").click();
      await button(page, "Setup").click();
      await expectLocator(
        page.getByRole("heading", name: "Browser", exact: true),
      ).toBeVisible();
      await expectLocator(
        page.getByRole("heading", name: "Server", exact: true),
      ).toBeVisible();
      await expectLocator(page.getByText("Flutter SDK", exact: true))
          .toHaveCount(0);
      final response = page.waitForResponse(
        predicate: (r) =>
            r.url().endsWith("/api/overview") &&
            r.request().postDataJSON()["action"] == "setupCheck",
      );
      await button(page, "Check again").click();
      expect((await response).ok(), isTrue);
      final download = page.waitForDownload();
      await button(page, "Export diagnostics").click();
      final file = await download;
      await _completed(file, "factory-setup.json");
      final contents = await _download(file);
      expect(contents.keys.toList()..sort(), [
        "at",
        "browser",
        "checks",
        "host",
        "schema",
      ]);
      expect(contents["host"], "server");
      expect(
        [for (final c in contents["checks"]) c["id"]],
        ["profile", "board", "reports", "checkout", "git", "checkoutWrite"],
      );
      expect(
        [for (final c in contents["browser"]) c["id"]],
        ["session", "files", "downloads"],
      );
      for (final c in [
        ...contents['browser'] as List,
        ...contents['checks'] as List,
      ])
        expect(c.keys.toList()..sort(), ["id", "state"]);
      await _fits(390);
    },
  );

  browserCase("Missing Flutter only disables starts, keeps history and rechecks on refresh", () async {
    await login(page);

    await page.route(
      '$_origin/api/overview',
      (route) => route.fulfill(
        json: {
          'tools': true,
          'projects': [
            {
              'key': 'demo',
              'repository': 'demo',
              'directory': '/demo',
              'packages': [],
            },
          ],
        },
      ),
    );
    String? issue = 'sdk';
    await page.route(
      '$_origin/api/checks',
      (route) => route.fulfill(
        json: {
          'startIssue': issue,
          'history': [],
          'output': 'Previous test run',
        },
      ),
    );
    await page.getByRole("navigation").getByText("Projects").click();
    await button(page, "Packages").click();
    await button(page, "Flutter tests").click();
    await expectLocator(button(page, "flutter test")).toBeDisabled();
    await expectLocator(page.getByText("Previous test run")).toBeVisible();
    issue = null;
    await page.getByRole("dialog").getByRole("button", name: "Reload").click();
    await expectLocator(button(page, "flutter test")).toBeEnabled();
  });

  browserCase("Create, discontinue and check in isolation", () async {
    await login(page);
    await page.getByRole("navigation").getByText("Projects").click();
    await button(page, "Backups").click();
    await button(page, "Creating a secure").click();
    await expectLocator(page.getByText(RegExp(r'Backup created')))
        .toBeVisible();
    await expectLocator(page.getByText(RegExp(r'SHA-256 [a-f0-9]{64}')).first)
        .toBeVisible();
    await button(page, "Prepare trial").first.click();
    await button(page, "Cancel").click();
    await expectLocator(page.getByRole("dialog")).toHaveCount(0);
    await button(page, "Prepare trial").first.click();
    await button(page, "Starting the sample").click();
    await expectLocator(page.getByText("Trial passed")).toBeVisible();
    await expectLocator(page.getByText(RegExp(r'Omitted on import')))
        .toBeVisible();
  });
  browserCase("Viewer does not see backups", () async {
    await login(page, "viewer");
    await page.getByRole("navigation").getByText("Projects").click();
    await expectLocator(button(page, "Backups")).toHaveCount(0);
  });

  browserCase(
    "Platform reports keep separate commits and leave emulated Pi open",
    () async {
      await login(page);
      await page.getByRole("navigation").getByText("Projects").click();
      await button(page, "Acceptance").click();
      final upload = page.getByLabel("Import report");
      for (final commit in [("1" * 40), ("2" * 40)]) {
        final report = {
          'schema': 'softwarefactory.platform.v1',
          'commit': commit,
          'target': 'pi-arm64',
          'mode': 'emulated',
          'version': '2.0.0-rc.10',
          'runtime': '27.0.1',
          'createdAt': '2025-01-01T10:00:00Z',
          'checks': {
            for (final name in [
              'container',
              'login',
              'status',
              'board',
              'restart',
              'relogin',
              'statusAfter',
              'persisted',
            ])
              name: {'status': 'passed', 'ms': 17},
          },
        };
        await upload.setInputFiles(_upload(report, name: 'platform.json'));
        await expectLocator(page.getByText(commit, exact: true)).toBeVisible();
      }
      await expectLocator(
        page.getByText(
          RegExp(r'Pending for the installed commit · Raspberry Pi'),
        ),
      ).toBeVisible();
      final entries = page
          .locator("summary")
          .filter(hasText: "Raspberry Pi · ARM64 · Emulation");
      await expectLocator(entries).toHaveCount(2);
      await entries.first.click();
      await expectLocator(page.getByText("Status after restart").first)
          .toBeVisible();
    },
  );
}
