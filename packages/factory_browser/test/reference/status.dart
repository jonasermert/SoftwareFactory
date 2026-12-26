part of '../reference_contracts_test.dart';

void _status() {
  final at = "2026-12-19T13:00:00Z";
  final today = DateTime.parse(at).millisecondsSinceEpoch ~/ 1000;
  final sample = {
    'at': at,
    "stored": true,
    "components": {"api": true, "board": false, "scheduler": null},
    "history": {
      "api": {
        "2026-12-19": [1, 1],
        "2026-12-18": [2, 3],
        "2026-12-01": [0, 1],
      },
    },
    "incidents": [
      {"component": "api", "start": today - 100, "end": today - 5},
      {"component": "board", "start": today - 800000, "end": null},
      {"component": "api", "start": today - 900000, "end": today - 800000},
    ],
  };
  setUp(() async {
    await page.setViewportSize(320, 780);
    await page.route(
      "$_origin/api/status",
      (route) => route.fulfill(json: sample),
    );
    await page.goto("/status");
    await expectLocator(page.getByRole("status"))
        .toHaveText("Detection of the disturbance");
  });
  browserCase(
    "UTC range, weighted totals, keyboard navigation and mobile selection",
    () async {
      final strip = page.getByRole(
        "group",
        name: "Dashboard API · Daily Values",
      );
      final date = page.getByLabel("Dashboard API · Date");
      await expectLocator(strip.getByRole("button")).toHaveCount(90);
      await expectLocator(strip.locator('[tabindex="0"]')).toHaveCount(1);
      await expectLocator(page.getByText("60.00 % successful")).toBeVisible();
      await page.getByRole("button", name: "7 Days", exact: true).click();
      await expectLocator(strip.getByRole("button")).toHaveCount(7);
      await expectLocator(page.getByText("75.00 % successful")).toBeVisible();
      await strip.locator('[tabindex="0"]').focus();
      await page.keyboard.press("ArrowLeft");
      await expectLocator(date).toHaveValue("2026-12-18");
      await expectLocator(
        strip.getByRole("button", name: RegExp('2/3 successful')),
      ).toBeFocused();
      await page.keyboard.press("Home");
      await expectLocator(date).toHaveValue("2026-12-13");
      await page.keyboard.press("End");
      await expectLocator(date).toHaveValue("2026-12-19");
      await date.selectOption("2026-12-16");
      await expectLocator(strip.locator('[tabindex="0"]'))
          .toHaveAccessibleName(RegExp(r'No measurement'));
      await date.focus();
      await page.keyboard.press("Tab");
      await expectLocator(
        page
            .getByRole("group", name: RegExp('Tasks'))
            .locator('[tabindex="0"]'),
      ).toBeFocused();
      await _fits(320);
    },
  );
  browserCase(
    "Incident filters retain ongoing outages across the range boundary",
    () async {
      final incidents = page.getByRole("article");
      await expectLocator(incidents).toHaveCount(3);
      await page.getByRole("button", name: "7 Days", exact: true).click();
      await expectLocator(incidents).toHaveCount(2);
      await page.getByRole("button", name: "Open only").click();
      await expectLocator(incidents).toHaveCount(1);
      await expectLocator(incidents).toContainText("Open");
      await page.getByLabel("Component", exact: true).selectOption("api");
      await expectLocator(incidents).toHaveCount(0);
      await page.getByRole("button", name: "Open only").click();
      await expectLocator(incidents).toHaveCount(1);
    },
  );
}
