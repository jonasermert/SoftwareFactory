part of '../reference_contracts_test.dart';

void _orders() {
  browserCase(
    "Factory order validates changes, downloads JSON and keeps both revisions",
    () async {
      await login(page);
      await page.getByRole("navigation").getByText("Tasks").click();
      await button(page, "New task").click();
      await page.getByPlaceholder("Title").fill("Application sample");
      await button(page, "Save").click();
      final card = page
          .locator("article")
          .filter(has: button(page, "Application sample"));
      final order = card.getByRole("button", name: RegExp(r'Work order'));
      await order.click();
      final dialog = page.getByRole("dialog");
      await expectLocator(dialog.getByRole("alert"))
          .toContainText("Acceptance criteria");
      await expectLocator(button(page, "Export JSON")).toBeDisabled();
      for (final [key, val] in [
        ["Source issue", "82"],
        ["Scope", "Board"],
        ["Acceptance criteria", "Testable"],
        ["Required tests", "Widget"],
      ]) {
        await dialog.getByLabel(key, exact: true).fill(val);
      }
      for (final v in [1, 2]) {
        if (v == 2) {
          await order.click();
          await dialog.getByLabel("Required tests").fill("Widget and browser");
        }
        await expectLocator(button(page, "Export JSON")).toBeDisabled();
        await button(page, "Preview check").click();
        if (v == 2)
          await expectLocator(dialog.getByText("Changes compared to v1"))
              .toBeVisible();
        final pending = page.waitForDownload();
        await button(page, "Export JSON").click();
        final file = await pending;
        final doc = await _download(file);
        expect(doc["schema"], "softwarefactory.order.v1");
        expect(doc["version"], v);
        expect(doc["issue"], "82");
        await expectLocator(order)
            .toContainText("v$v · ${doc['sha256'].substring(0, 8)}");
      }
      await order.click();
      await dialog.getByLabel("Version").selectOption("1");
      await expectLocator(dialog.getByLabel("Required tests"))
          .toHaveValue("Widget");
      await expectLocator(dialog.getByLabel("Required tests")).not
          .toBeEditable();
      await dialog.getByText(RegExp(r'Test run · v1')).click();
      await expectLocator(dialog.getByText("implementer", exact: true))
          .toBeVisible();
      await expectLocator(
        dialog.getByText(RegExp(r'Profile · softwarefactory · warp-factory')),
      ).toBeVisible();
      // Both backends serve the same reference UI. Only the legacy planner
      // should propose Python. A stale Dart order must fail this comparison.
      final legacy = dialog.getByText(RegExp(r'python -m unittest'));
      final dart = dialog.getByText(
        RegExp(r'dart run tools/check_dart_desktop\.dart'),
      );
      if (Platform.environment['DART_TEST_BOARD'] == 'reference') {
        await expectLocator(legacy).toBeVisible();
        await expectLocator(dart).toHaveCount(0);
      } else {
        await expectLocator(dart).toBeVisible();
        await expectLocator(legacy).toHaveCount(0);
      }
      await dialog.getByLabel("Version").selectOption("2");
      await expectLocator(dialog.getByText(RegExp(r'Test run · v2')))
          .toBeVisible();
      await expectLocator(dialog.getByText(RegExp(r'Test run · v1')))
          .toHaveCount(0);
    },
  );

  browserCase("Independent approval and review require a reason and commit evidence", () async {
    await login(page);
    Future<void> board() =>
        page.getByRole("navigation").getByText("Tasks").click();
    await board();
    await button(page, "New task").click();
    await page.getByPlaceholder("Title").fill("Release sample");
    await button(page, "Save").click();
    await page
        .locator("article")
        .filter(has: button(page, "Release sample"))
        .getByRole("button", name: RegExp(r'Work order'))
        .click();
    final dialog = page.getByRole("dialog");
    for (final [key, val] in [
      ["Source issue", "84"],
      ["Scope", "README.md"],
      ["Acceptance criteria", "Links valid"],
      ["Required tests", "Link check"],
    ])
      await dialog.getByLabel(key, exact: true).fill(val);
    await button(page, "Preview check").click();
    await button(page, "Export JSON").click();
    await _showApprovals();
    final item = dialog.locator("summary").filter(hasText: "Release sample");
    await item.click();
    final card = dialog.locator("details").filter(hasText: "Release sample");
    await expectLocator(card.getByText(RegExp(r'Another account')))
        .toBeVisible();
    await expectLocator(button(page, "Approve")).toHaveCount(0);
    await page.context().clearCookies();
    await login(page, "reviewer");
    await board();
    await _showApprovals();
    await dialog.getByLabel("Release project").selectOption("softwarefactory");
    await dialog.getByLabel("Decision type").selectOption("review");
    await expectLocator(item).toHaveCount(0);
    await dialog.getByLabel("Decision type").selectOption("spec");
    await item.click();
    await expectLocator(button(page, "Approve")).toBeDisabled();
    await card.getByLabel("Reason").fill("Clearly targeted");
    await button(page, "Approve").click();
    await expectLocator(dialog.getByText("Decision stored.")).toBeVisible();
    await dialog.getByLabel("Decision type").selectOption("review");
    await item.click();
    await card.getByLabel("Reason").fill("Check the links");
    await expectLocator(button(page, "Approve")).toBeDisabled();
    await dialog
        .getByLabel("Test demonstration for release")
        .fill("Link check passed");
    await button(page, "Approve").click();
    await expectLocator(item).toContainText("Review · Approved");
    await item.click();
    await expectLocator(dialog.getByText("Evidence · Link check passed"))
        .toBeVisible();
    await _openOperations();
    await button(page, "Queue").click();
    await expectLocator(dialog.getByText(RegExp(r'· Waiting'))).toBeVisible();
    await button(page, "Start").click();
    // The worker can still be running when the first status request completes.

    final passed = dialog.getByText(RegExp('· Passed'));
    final timer = Stopwatch()..start();
    do {
      await button(page, 'Update status').click();
      if (await passed.isVisible()) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    } while (timer.elapsed < const Duration(seconds: 8));
    await expectLocator(passed).toBeVisible();
    await dialog.getByLabel("Area").selectOption("timeline");
    await expectLocator(dialog.getByText(RegExp(r'qa · tree'))).toBeVisible();
    await button(page, "Update status").click();
    await button(page, "Open test report").first.click();
    await expectLocator(dialog.getByText(RegExp(r'Check report · ')))
        .toBeVisible();
  });

  browserCase(
    "Operations navigation, budgets and recovery on narrow screens",
    () async {
      await page.setViewportSize(390, 850);
      await login(page);
      await page.getByRole("navigation").getByText("Tasks").click();
      await _showApprovals();
      await _openOperations();
      final dlg = page.getByRole("dialog");
      final select = dlg.getByLabel("Area", exact: true);
      await expectLocator(select.locator("option").nth(19)).toBeAttached();
      await select.selectOption("budgets");
      await dlg
          .getByRole("combobox", name: "Currency", exact: true)
          .selectOption("USD");
      await dlg.getByLabel("Seconds", exact: true).fill("75");
      await dlg.getByLabel("Cent", exact: true).fill("100");
      await dlg.getByLabel("Warning off %", exact: true).fill("70");
      await button(page, "Save limit").click();
      await expectLocator(dlg.getByText(RegExp(r'75 s · 100 Cent')))
          .toBeVisible();

      for (final option in (await select.locator('option').all()).take(20)) {
        final opt = (await option.getAttribute('value'))!;
        await select.selectOption(opt);
        await expectLocator(select).toHaveValue(opt);
        await expectLocator(dlg.getByRole("alert")).toHaveCount(0);
        if (opt == "ci_health") {
          await expectLocator(dlg.getByText(RegExp(r'First step failed')).first)
              .toBeVisible();
          await dlg.getByLabel("Filtering entries").fill("Windows Desktop");
          await expectLocator(dlg.getByText(RegExp(r'Web acceptance · ')))
              .toHaveCount(0);
        }
      }
    },
  );

  browserCase(
    "Evidence board shows all roadmap groups and no automatic release",
    () async {
      await login(page);
      await page.getByRole("navigation").getByText("Tasks").click();
      await _showApprovals();
      await _openOperations();
      final dialog = page.getByRole("dialog");
      await dialog.getByLabel("Area", exact: true).selectOption("phase_review");
      await expectLocator(dialog.getByText(RegExp(r'of 293 verified')))
          .toBeVisible();
      await expectLocator(dialog.getByText(RegExp(r'No automatic release')))
          .toBeVisible();
      await expectLocator(
        dialog.getByRole(
          "heading",
          name: "491–500 · Total and reference projects",
          exact: true,
          level: 3,
        ),
      ).toBeVisible();
      await expectLocator(button(page, "Submit for check")).toBeVisible();
    },
  );
}

Future<void> _showApprovals() async {
  // Loading orders changes the height of the centered dialog. On small
  // viewports that can move Operations between pointer down and pointer up.
  final response = page.waitForResponse(
    predicate: (r) =>
        r.url() == '$_origin/api/overview' &&
        r.request().postDataJSON()?['action'] == 'approvals',
  );
  await button(page, "Approval center").click();
  expect((await response).status(), 200);
  final dialog = page.getByRole('dialog');
  await expectLocator(dialog.getByText(RegExp(r'^\d+ open · \d+ orders$')))
      .toBeVisible();
}

Future<void> _openOperations() async {
  final response = page.waitForResponse(
    predicate: (r) =>
        r.url() == '$_origin/api/overview' &&
        r.request().postDataJSON()?['action'] == 'operations',
  );
  await button(page, "Operations").click();
  expect((await response).status(), 200);
}
