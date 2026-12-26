// Captured spec-stage metadata. This fixture never grants approval.
const pilotSnapshot = r'''{
  "id": "regression-pilot",
  "contract": "Two independent regression tests without productive changes. First take the package, then check the app. No new packet dependency, release or automatic merge.\n",
  "checked": 1797596483,
  "projects": [
    {
      "project": "demobutton",
      "repository": "sample_apps/demobutton",
      "base": "master",
      "branch": "factory/regression-pilot-demobutton",
      "scope": "When reducing maxDepth must not remain an outdated framework.",
      "after": [],
      "issue": 3,
      "pr": 4,
      "spec": "6f644c7dcfcc06fee6b022be543937e49461c564",
      "status": "spec-only",
      "head": "6f644c7dcfcc06fee6b022be543937e49461c564",
      "draft": true,
      "state": "OPEN",
      "waiting": [],
      "action": "spec",
      "specDecision": null,
      "decision": null
    },
    {
      "project": "demoexpenses",
      "repository": "sample_apps/demoexpenses",
      "base": "main",
      "branch": "factory/regression-pilot-demoexpenses",
      "scope": "Verify one entry for 123 cents after correcting 1,234 to 1,23.",
      "after": [
        "demobutton"
      ],
      "issue": 4,
      "pr": 5,
      "spec": "d8db4ffe0e835083b690315fc3697d6a90d252f2",
      "status": "waiting",
      "head": "d8db4ffe0e835083b690315fc3697d6a90d252f2",
      "draft": true,
      "state": "OPEN",
      "waiting": [
        "demobutton"
      ],
      "action": null,
      "specDecision": null,
      "decision": null
    }
  ],
  "complete": false,
  "revision": "test-only"
}''';
