part of '../reference_contracts_test.dart';

void _dashboard() {
  browserCase(
    "Public status, no private requests, legacy link and offline handling",
    () async {
      final requests = <String>[];
      page.onRequest.listen((r) => requests.add(Uri.parse(r.url()).path));
      await page.goto("/status");
      await expectLocator(page.getByRole("heading", name: "Tasks and Accounts"))
          .toBeVisible();
      expect(requests.where((s) => s.startsWith("/api/")), ["/api/status"]);
      expect(requests, isNot(contains("/Dashboard.js")));
      await page.goto("/#/status");
      await expectLocator(page.getByRole("heading", name: "Tasks and Accounts"))
          .toBeVisible();
      await page.route("$_origin/api/status", (route) => route.abort());
      await button(page, "Refresh").click();
      await expectLocator(page.getByText(RegExp(r'Last known state')))
          .toBeVisible();
    },
  );
  browserCase("Admin navigation and CSV export", () async {
    final errors = <String>[];
    page.onPageError.listen((e) => errors.add(e.message));
    await login(page);
    await page.getByRole("navigation").getByText("Projects").click();
    for (final tab in [
      "Pilots",
      "Project overview",
      "Quality",
      "Monitoring",
      "Packages",
      "Security",
      "Releases",
    ]) {
      final response = page.waitForResponse(
        predicate: (r) =>
            RegExp(r'api/(pilots|overview|monitor)$').hasMatch(r.url()),
      );
      await button(page, tab).click();
      expect((await response).ok(), isTrue);
      await expectLocator(page.getByText("Loading …")).toHaveCount(0);
      await expectLocator(page.getByRole("alert")).toHaveCount(0);
      if (tab == "Monitoring") {
        await button(page, "Flutter Bench").click();
        await expectLocator(page.getByText("Methodology")).toBeVisible();
        await button(page, "Close").click();
      }
    }
    for (final name in ["Agents", "Runs", "GitHub", "Knowledge", "Analysis"]) {
      await page.getByRole("navigation").getByText(name).click();
      await expectLocator(page.getByRole("heading", name: name, exact: true))
          .toBeVisible();
      await expectLocator(page.getByText("Loading …")).toHaveCount(0);
    }
    final download = page.waitForDownload();
    await button(page, "CSV").click();
    await _completed(await download, "factory-analytics.csv");
    await button(page, "admin").click();
    await expectLocator(page.getByText("User management")).toBeVisible();
    await button(page, "Sign out").click();
    await expectLocator(page.getByLabel("Username")).toBeVisible();
    expect(errors, isEmpty);
  });
  browserCase("Mobile tasks, checklist, comments and archive", () async {
    await page.setViewportSize(390, 844);
    await login(page);
    await page.getByRole("navigation").getByText("Tasks").click();
    await button(page, "New task").click();
    await page.getByPlaceholder("Title").fill("Web test");
    await page
        .getByPlaceholder("Description (Markdown))")
        .fill("**Important**");
    await button(page, "Add checklist item").click();
    await page.getByPlaceholder("Checklist item").fill("Mobil");
    await button(page, "Save").click();
    await page.getByLabel("Mobil").click();
    await expectLocator(page.getByLabel("Mobil")).toBeChecked();
    await page.getByLabel("Status", exact: true).selectOption("doing");
    await expectLocator(page.getByLabel("Status", exact: true))
        .toHaveValue("doing");
    await button(page, "Web test").click();
    await page.getByPlaceholder("Comments").fill("Verified");
    await button(page, "Commentary").click();
    await expectLocator(button(page, "History · 1")).toBeVisible();
    await button(page, "Archiving").click();
    await expectLocator(button(page, "Web test")).toHaveCount(0);
    await button(page, "Archive").click();
    await button(page, "Recovery").click();
    await expectLocator(button(page, "Web test")).toHaveCount(0);
    await _fits(390);
  });
  browserCase("Viewer has no privileged controls", () async {
    await login(page, "viewer");
    await page.getByRole("navigation").getByText("Projects").click();
    await expectLocator(button(page, "Releases")).toHaveCount(0);
    await expectLocator(button(page, "Acceptance")).toHaveCount(0);
    await expectLocator(button(page, "Setup")).toHaveCount(0);
    final denied = await _post('overview', {'action': 'setupCheck'});
    expect(denied.status(), 403);
    await page.getByRole("navigation").getByText("Tasks").click();
    await expectLocator(button(page, "New task")).toHaveCount(0);
    await page.getByText("System status ↗").click();
    await expectLocator(page.getByRole("heading", name: "Tasks and Accounts"))
        .toBeVisible();
  });
  browserCase(
    "Stale edit refreshes the board without overwriting the newer revision",
    () async {
      await login(page);
      await page.getByRole("navigation").getByText("Tasks").click();
      await button(page, "New task").click();
      await page.getByPlaceholder("Title").fill("Parallel");
      await button(page, "Save").click();
      await button(page, "Parallel").click();
      final other = await page.context().newPage();
      await other.goto("/");
      await other.getByRole("navigation").getByText("Tasks").click();
      await button(other, "Parallel").click();
      await other.getByPlaceholder("Title").fill("New revision");
      await button(other, "Save").click();
      await expectLocator(button(other, "New revision")).toBeVisible();
      await button(page, "Save").click();
      await expectLocator(page.getByText(RegExp(r'Not saved'))).toBeVisible();
      await button(page, "Close").click();
      await expectLocator(button(page, "New revision")).toBeVisible();
      await button(page, "Activity").click();
      await button(page, "Mark all as read").click();
      await expectLocator(button(page, "Only problems")).toBeVisible();
    },
  );
  browserCase(
    "Release approval binds notes, checksum and exact repository tag",
    () async {
      await login(page);
      final plan = <String, dynamic>{
        "key": "demo",
        "repository": "sample_apps/demo",
        "version": "1.0.0",
        "suggested": "1.0.0",
        "tag": "v1.0.0",
        "notes": "Test",
        "fingerprint": "abc",
        "targets": ["web"],
      };
      final job = {
        ...plan,
        "target": "web",
        "state": "ready",
        "id": ("a" * 32),
        "file": "test.zip",
        "sha256": ("b" * 64),
      };
      Map<String, dynamic>? published;
      await page.route("$_origin/api/overview", (route) async {
        final body = route.request().postDataJSON();
        if (body["action"] == "releasePublish") published = body;
        final json = body["action"] == "releaseList"
            ? {
                "tools": true,
                "projects": [plan],
              }
            : body["action"] == "releasePlan"
            ? {"plan": plan, "history": []}
            : body["action"] == "releaseBuild"
            ? {"job": job}
            : {
                "job": {...job, "state": "published"},
              };
        await route.fulfill(json: json);
      });
      page.onDialog.listen((d) => d.accept());
      await page.getByRole("navigation").getByText("Projects").click();
      await button(page, "Releases").click();
      await button(page, "Starting the build").click();
      await expectLocator(page.getByText("Download build ↓"))
          .toHaveAttribute("href", "/api/release-build/" + job["id"]);
      await expectLocator(button(page, "Publishing on GitHub")).toBeDisabled();
      expect(published, isNull);
      for (final checkbox in await page.getByRole("checkbox").all())
        if ((await checkbox.getAttribute("required")) != null)
          await checkbox.check();
      final input = page.getByLabel(RegExp(r'to confirm'));
      await input.fill("wrong");
      await expectLocator(button(page, "Publishing on GitHub")).toBeDisabled();
      expect(published, isNull);
      await input.fill("sample_apps/demo@v1.0.0");
      final submit = button(page, "Publishing on GitHub");
      await expectLocator(submit).toBeEnabled();
      await page.getByLabel("Changelog", exact: true).fill("Revised");
      await expectLocator(submit).toBeDisabled();
      await expectLocator(input).toHaveValue("");
      await input.fill("sample_apps/demo@v1.0.0");
      await expectLocator(submit).toBeDisabled();
      for (final label in [
        "Publication released",
        "Build and SHA-256 verified",
        "Changelog checked",
      ])
        await page.getByLabel(label).check();
      await expectLocator(submit).toBeEnabled();
      await button(page, "Publishing on GitHub").click();
      await expectLocator(page.getByText(RegExp(r'web · published')))
          .toBeVisible();
      _includes(published, {
        "key": "demo",
        "id": job["id"],
        "sha256": job["sha256"],
        "notes": "Revised",
        "checks": ["notes", "artifact", "approval"],
      });
    },
  );
  browserCase(
    "Admin can create a scoped user and change the display name",
    () async {
      await login(page);
      await button(page, "Activity").click();
      await page.getByLabel("Refresh interval", exact: true).selectOption("0");
      await button(page, "Close").click();
      await button(page, "admin").click();
      await button(page, "Create account").click();
      await page.getByPlaceholder("Username").fill("web-user");
      await page
          .getByPlaceholder("Password · at least 15 characters", exact: true)
          .fill("only-for-this-test");
      await page.getByLabel("jonasermert/softwarefactory", exact: true).check();
      await button(page, "Save account").click();
      await expectLocator(page.getByText("web-user · viewer")).toBeVisible();
      await page.getByLabel("Display name").fill("Unsaved name");
      await page.route(
        "$_origin/api/account",
        (route) =>
            route.fulfill(status: 400, json: {"error": "Profiles rejected"}),
        times: 1,
      );
      await button(page, "Save display name").click();
      await expectLocator(page.getByRole("alert"))
          .toHaveText("Profiles rejected");
      await expectLocator(page.locator("header")).not
          .toContainText("Unsaved name");
      await page.getByLabel("Display name").fill("Admin Web");
      // Force the profile response to arrive after the dialog is unmounted.
      final gate = Completer<void>();
      final pending = page.waitForRequest(
        predicate: (r) =>
            r.url().endsWith("/api/account") &&
            r.postDataJSON()?["action"] == "profile",
      );
      await page.route("$_origin/api/account", (route) async {
        if (route.request().postDataJSON()?["action"] == "profile")
          await gate.future;
        await route.continue_();
      });
      try {
        await button(page, "Save display name").click();
        await pending;
        await button(page, "Close").click();
        await expectLocator(page.getByRole("dialog")).toHaveCount(0);
        await expectLocator(button(page, "admin")).toBeVisible();
      } finally {
        gate.complete();
      }
      await expectLocator(button(page, "Admin Web")).toBeVisible();
      await button(page, "Admin Web").click();
      await expectLocator(page.getByLabel("Display name"))
          .toHaveValue("Admin Web");
    },
  );
  browserCase(
    "Stale advisory data blocks updates, fresh data allows a guarded preview",
    () async {
      await login(page);
      Map<String, dynamic>? preview;
      await page.route("$_origin/api/overview", (route) async {
        final body = route.request().postDataJSON();
        final fresh = body["action"] == "securityRefresh";
        final finding = {
          "name": "example",
          "severity": "HIGH",
          "version": "1.0.0",
          "direct": true,
          "cves": ["CVE-TEST"],
          "upgradable": true,
        };
        if (body["action"] == "preparePackage") preview = body;
        final json = preview != null
            ? {
                "id": "sample",
                "state": "ready",
                "changes": [
                  {"before": "1.0.0", "after": "1.0.1"},
                ],
              }
            : {
                "status": fresh ? "current" : "cached",
                "stale": !fresh,
                "tools": true,
                "rows": [
                  {
                    "key": "demo",
                    "repository": "demo",
                    "directory": "/demo",
                    "findings": [finding],
                  },
                ],
              };
        await route.fulfill(json: json);
      });
      await page.getByRole("navigation").getByText("Projects").click();
      await button(page, "Security").click();
      final update = button(page, "Checking security update");
      await expectLocator(update).toBeDisabled();
      await button(page, "Update safety data").click();
      await update.click();
      await button(page, "Prepare a Preview").click();
      await expectLocator(button(page, "Accepting changes")).toBeVisible();
      _includes(preview, {
        "key": "demo",
        "package": "example",
        "security": true,
        "directory": "/demo",
      });
    },
  );
  browserCase(
    "Filtered reports show project coverage delta and exported context",
    () async {
      await login(page);
      await page.route("$_origin/api/snapshot", (route) async {
        final response = await route.fetch(
          headers: {...route.request().headers(), "if-none-match": "none"},
        );
        final snapshot = response.json();
        snapshot["runs"] = [
          for (final percent in [75, 60])
            {
              "project": "softwarefactory",
              "status": "passed",
              "coverage": {"percent": percent},
              "steps": [],
              "head": "abcdef",
            },
        ];
        await route.fulfill(json: snapshot);
      });
      await button(page, "Refresh").click();
      await page.getByRole("navigation").getByText("Runs").click();
      await expectLocator(page.getByText(RegExp(r'Δ 15.0 percentage points')))
          .toBeVisible();
      await page.route(
        "$_origin/api/knowledge",
        (route) => route.fulfill(
          json: {
            "status": "ready",
            "meta": {"project": "softwarefactory"},
            "hits": [
              {
                "path": "README.md",
                "text": "Test",
                "start": 1,
                "end": 3,
                "url": "https://example.org",
              },
            ],
          },
        ),
      );
      await page
          .getByLabel("Project", exact: true)
          .selectOption("softwarefactory");
      await page.getByRole("navigation").getByText("Knowledge").click();
      await expectLocator(page.getByText(RegExp(r'README.md'))).not
          .toHaveAttribute("href", RegExp(r'.'));
      final download = page.waitForDownload();
      await button(page, "Context as JSON").click();
      await _completed(await download, "factory-context.json");
    },
  );
}
