part of '../reference_contracts_test.dart';

void _terminal() {
  browserCase("Terminal scopes output and cancels an active command", () async {
    await page.route("$_origin/api/overview", (route) async {
      final body = route.request().postDataJSON();
      if (body["action"] != "cli") return route.continue_();
      if (body["op"] == "list")
        return route.fulfill(
          json: {
            "projects": ["demo", "other"],
            "configured": true,
            "jobs": [],
            "readiness": {
              "ready": body["project"] == "demo",
              "verified": body["project"] == "demo",
              "commit": ("a" * 40),
              "write": false,
              "checks": false,
              "reason": "Checking origin",
            },
            "commands": ["cli info"],
          },
        );
      return route.fulfill(
        json: {
          "project": body["project"],
          "id": "sample",
          "command": "cli info",
          "state": body["op"] == "cancel" ? "cancelled" : "running",
          "elapsed": 1,
          "output": "Example output",
          "code": null,
          "truncated": false,
          "confirm": false,
        },
      );
    });
    await login(page);
    await page.getByRole("navigation").getByText("Terminal").click();
    await expectLocator(page.getByText("Start-up ready")).toBeVisible();
    await page.getByRole("button", name: "cli info", exact: true).click();
    await page.getByLabel("CLI command").press("Enter");
    await expectLocator(page.getByRole("log")).toContainText("Example output");
    await page.getByRole("button", name: "Cancel").click();
    await expectLocator(page.getByRole("log")).toContainText("Cancelled");
    await page.getByLabel("Terminal project").selectOption("other");
    await expectLocator(page.getByText("Checking origin")).toBeVisible();
    await expectLocator(page.getByRole("log")).not
        .toContainText("Example output");
  });
}
