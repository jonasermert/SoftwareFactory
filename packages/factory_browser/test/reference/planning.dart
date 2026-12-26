part of '../reference_contracts_test.dart';

void _planning() {
  browserCase(
    "GitHub issue preview, cancellation and reopening the same card",
    () async {
      await login(page);
      Future<void> github() async {
        await page.getByRole("navigation").getByText("GitHub").click();
        await page.getByLabel("Area", exact: true).selectOption("issues");
      }

      await github();
      final issue = page
          .locator("article")
          .filter(hasText: "Test order 78")
          .first;
      final preview = issue.getByRole("button", name: "Taking on a task");
      await preview.click();
      final modal = page.getByRole("dialog");
      await expectLocator(modal.getByRole("link")).toHaveAttribute(
        "href",
        "https://github.com/jonasermert/softwarefactory/issues/78",
      );
      await modal.getByText("Cancel").click();
      await preview.click();
      await modal.getByRole("button", name: "Create task").click();
      await expectLocator(
        modal.getByText(RegExp(r'Source · jonasermert/softwarefactory #78')),
      ).toBeVisible();
      final title = await modal.getByRole("heading").first.innerText();
      await modal.getByText("Close").click();
      await github();
      await issue.getByText(title + " Open").click();
      await expectLocator(modal.getByRole("heading").first).toHaveText(title);
    },
  );
  browserCase("Viewer can read issues without importing", () async {
    await login(page, "viewer");
    await page.getByRole("navigation").getByText("GitHub").click();
    await page.getByLabel("Area", exact: true).selectOption("issues");
    await expectLocator(page.getByRole("link", name: RegExp(r'Test order 79')))
        .toBeVisible();
    await expectLocator(button(page, "Taking on a task")).toHaveCount(0);
  });

  browserCase("Dependencies block moves and archive until predecessors finish, including reopen", () async {
    await login(page);
    await page.getByRole("navigation").getByText("Tasks").click();
    final first = "Prepare for the acceptance",
        second = "Performing the acceptance";
    Locator card(String name) =>
        page.locator("article").filter(has: button(page, name));
    for (final title in [first, second]) {
      await button(page, "New task").click();
      await page.getByPlaceholder("Title").fill(title);
      if (title == second) {
        final select = page.getByLabel("Adding condition");
        final id = await select
            .locator("option")
            .filter(hasText: first)
            .getAttribute("value");
        await select.selectOption(id!);
      }
      await button(page, "Save").click();
      await expectLocator(button(page, title)).toBeVisible();
    }
    final reason = card(second).getByText(RegExp(r'Blocked · Wait for'));
    await expectLocator(reason).toContainText(first);
    await expectLocator(
      card(first).getByRole("button", name: "Archiving", exact: true),
    ).toBeDisabled();
    await expectLocator(card(second).getByLabel("Status").locator("option"))
        .toHaveCount(1);
    await button(page, "Blocked").click();
    await expectLocator(button(page, first)).toHaveCount(0);
    await button(page, "Blocked").click();
    await card(first).getByLabel("Status").selectOption("done");
    await expectLocator(reason).toHaveCount(0);
    await card(second).getByLabel("Status").selectOption("doing");
    await expectLocator(card(second).getByLabel("Status")).toHaveValue("doing");
    await card(first).getByLabel("Status").selectOption("todo");
    await expectLocator(reason).toBeVisible();
    await expectLocator(card(second).getByLabel("Status")).toHaveValue("doing");
    await button(page, second).click();
    await page
        .getByRole("button", name: RegExp(r'Remove prerequisite #\d+'))
        .click();
    await button(page, "Save").click();
    await expectLocator(reason).toHaveCount(0);
    await expectLocator(
      card(first).getByRole("button", name: "Archiving", exact: true),
    ).toBeEnabled();
  });

  browserCase("Sprint preview can be cancelled, then carries open work into a later sprint", () async {
    await login(page);
    await page.getByRole("navigation").getByText("Tasks").click();
    await button(page, "New task").click();
    await page.getByPlaceholder("Title").fill("Sprint card");
    await button(page, "Save").click();
    await expectLocator(button(page, "Sprint card")).toBeVisible();
    final select = page.getByLabel("Milestone", exact: true);
    for (final [goal, date] in [
      ["Sprint One", "2028-02-29"],
      ["Sprint Two", "2028-03-01"],
    ]) {
      await button(page, "New milestone").click();
      await page.getByLabel("Delivery target").fill(goal);
      for (final label in ["Starting date", "End date"]) {
        final field = page.getByLabel(label, exact: true);
        // A date has no portable keyboard layout. Set the native DOM property
        // in Playwright's isolated world so the page observes both events.
        await field.focus();
        await field.evaluate(
          '(input, value) => input.value = value',
          arg: date,
          world: EvaluationWorld.utility,
        );
        await field.dispatchEvent(
          'input',
          eventInit: {'bubbles': true, 'composed': true},
        );
        await field.dispatchEvent('change', eventInit: {'bubbles': true});
        await expectLocator(field).toHaveValue(date);
      }
      await expectLocator(page.getByLabel('End date', exact: true))
          .toHaveAttribute('min', date);
      if (goal == "Sprint One")
        await page.getByLabel(RegExp(r'Sprint card')).check();
      await button(page, "Save planning").click();
      await expectLocator(page.getByRole("dialog")).toHaveCount(0);
    }
    final id = await select
        .locator("option")
        .filter(hasText: "Sprint One")
        .getAttribute("value");
    await select.selectOption(id!);
    await expectLocator(page.getByText("0 of 1 done")).toBeVisible();
    await button(page, "Check completion").click();
    await expectLocator(page.getByRole("dialog")).toContainText("Sprint card");
    await button(page, "Cancel").click();
    await expectLocator(button(page, "Sprint card")).toBeVisible();
    await button(page, "Check completion").click();
    final next = await select
        .locator("option")
        .filter(hasText: "Sprint Two")
        .getAttribute("value");
    await page.getByLabel("Objective of carry-over").selectOption(next!);
    await button(page, "Confirm closeout").click();
    await expectLocator(page.getByRole("dialog")).toHaveCount(0);
    await expectLocator(page.getByText("Milestone · Sprint Two")).toBeVisible();
    await select.selectOption(id);
    await expectLocator(button(page, "Check completion")).toHaveCount(0);
    await expectLocator(button(page, "Sprint card")).toHaveCount(0);
    await page.getByRole("navigation").getByText("Overview").click();
    await expectLocator(page.getByText("Sprint Two · softwarefactory"))
        .toBeVisible();
  });
  browserCase(
    "Viewer cannot edit milestones or see plans of other projects",
    () async {
      await login(page, "viewer");
      await page.getByRole("navigation").getByText("Tasks").click();
      await expectLocator(page.getByText("Sprint planning")).toBeVisible();
      await expectLocator(button(page, "New milestone")).toHaveCount(0);

      final attempts = await Future.wait([
        for (final project in ['softwarefactory', 'demobooks'])
          _post('tasks', {
            'action': 'saveMilestone',
            'project': project,
            'goal': 'Test',
            'start': '2027-01-01',
            'end': '2027-01-01',
            'cards': [],
            'milestone': null,
            'token': null,
          }),
      ]);
      expect(attempts.map((r) => r.status()), [403, 403]);
    },
  );
  browserCase(
    "Personal board saves filters, reopens on startup and isolates profiles",
    () async {
      await page.setViewportSize(390, 844);
      await login(page, "viewer");
      Future<void> board() =>
          page.getByRole("navigation").getByText("Tasks").click();
      await board();
      final selector = page.getByLabel("Personal view");
      final manage = page.getByText("Managing views");
      await page.getByLabel("Priority", exact: true).selectOption("critical");
      await page.getByLabel("Sorting").selectOption("due");
      await button(page, "Blocked").click();
      await manage.click();
      await page.getByLabel("View name").fill("My blockades");
      await button(page, "Newly save").click();
      await button(page, "As a start view").click();
      await expectLocator(button(page, "Remove start view")).toBeVisible();
      await expectLocator(page.getByText(RegExp(r'No tasks for this view')))
          .toBeVisible();
      await _fits(390);
      await page.reload();
      await board();
      await expectLocator(page.getByLabel("Sorting")).toHaveValue("due");
      await expectLocator(button(page, "Blocked"))
          .toHaveAttribute("aria-pressed", "true");
      await expectLocator(selector).toContainText("My blockades");
      await page.setViewportSize(1300, 890);
      await manage.click();
      await page.getByLabel("View name").fill("Current");
      await button(page, "Save changes").click();
      await expectLocator(selector).toContainText("Current");
      await button(page, "Reset").click();
      await expectLocator(page.getByLabel("Sorting")).toHaveValue("newest");
      await selector.selectOption({"label": "★ Current"});
      page.onDialog.take(1).listen((d) => d.accept());
      await button(page, "Delete view").click();
      await expectLocator(selector).not.toContainText("Current");
    },
  );

  browserCase(
    "Closed milestone view stays empty across sessions and account changes",
    () async {
      await login(page);

      Future<Map<String, dynamic>> task(Map<String, dynamic> data) async {
        final result = await _post('tasks', data);
        expect(result.status(), 200);
        return result.json();
      }

      const project = 'softwarefactory';
      final result = await task({
        'action': 'saveMilestone',
        'project': project,
        'milestone': null,
        'token': null,
        'goal': 'End of test',
        'start': '2027-01-01',
        'end': '2027-01-01',
        'cards': [],
      });
      final plan = (result['milestones'] as List).singleWhere(
        (p) => p['goal'] == 'End of test',
      );
      await task({
        'action': 'saveView',
        'name': 'Private Sprint',
        'view': null,
        'revision': null,
        'filters': {
          'project': project,
          'search': '',
          'priority': '',
          'agent': '',
          'sort': 'due',
          'milestone': plan['id'].toString(),
          'blocked': false,
          'overdue': false,
          'archive': false,
        },
      });
      await task({
        'action': 'closeMilestone',
        'project': project,
        'milestone': plan['id'],
        'token': plan['token'],
        'confirm': true,
        'target': null,
        'targetToken': null,
      });
      await page.reload();
      Future<void> board() =>
          page.getByRole("navigation").getByText("Tasks").click();
      await board();
      final selector = page.getByLabel("Personal view");
      await selector.selectOption({"label": "Private Sprint"});
      await expectLocator(page.getByText(RegExp(r'Milestone completed\.')))
          .toBeVisible();
      await expectLocator(button(page, "New task")).toHaveCount(0);
      await page.context().clearCookies();
      await login(page, "viewer");
      await board();
      await expectLocator(selector).toBeVisible();
      await expectLocator(selector).not.toContainText("Private Sprint");
    },
  );
}
