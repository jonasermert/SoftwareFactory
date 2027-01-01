part of '../../factory_reports.dart';

// Original examples define the accepted field names and scalar types.
const _trials = <int, _Map>{
  541: {
    "sample": {
      "before": "tree-a",
      "after": "tree-a",
      "clone": "tree-a",
      "untracked": 0,
      "patch_valid": true,
    },
    "goal": "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
  },
  551: {
    "sample": {
      "expected": ["lib/a.dart"],
      "conflicts": ["lib/a.dart"],
      "before": "v1",
      "after": "v2",
      "restored": "v1",
      "failed_tests": 0,
    },
    "goal": "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
  },
  561: {
    "sample": {
      "first": "tree-a",
      "repeated": "tree-a",
      "changed": 0,
      "overwritten": 0,
      "widget_passed": true,
    },
    "goal": "A new feature can be created twice without overwriting existing classes or tests.",
  },
  571: {
    "sample": {
      "demo": {
        "id": "demo",
        "endpoint": "demo.invalid",
        "icon": "orange",
        "storage": "demo",
      },
      "production": {
        "id": "app",
        "endpoint": "app.invalid",
        "icon": "blue",
        "storage": "main",
      },
      "demo_reads_production": false,
    },
    "goal": "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
  },
  581: {
    "sample": {
      "events": [1, 25, 50],
      "debounce_ms": 100,
      "expected_tests": ["notes"],
      "executed_tests": ["notes"],
      "before": "feature",
      "after": "main",
      "cancelled": true,
      "accepted": false,
    },
    "goal": "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
  },
  591: {
    "sample": {
      "web": "patch-a",
      "windows": "patch-a",
      "initial": "head",
      "restored": "head",
      "red": 1,
      "green": 0,
      "blockers": 0,
    },
    "goal": "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
  },
  601: {
    "sample": {
      "source": "a\n😀b",
      "offset": 3,
      "line": 2,
      "column": 3,
      "expected": ["u.Item"],
      "resolved": ["u.Item"],
      "unparsed": ["broken.dart"],
      "reported": ["broken.dart"],
    },
    "goal": "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
  },
  611: {
    "sample": {
      "edges": ["ui>domain", "domain>sql"],
      "source": "ui",
      "forbidden": "sql",
      "reported": ["ui", "domain", "sql"],
      "expiry": "2026-03-01",
      "observed": "2026-03-02",
      "blocked": true,
    },
    "goal": "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
  },
  621: {
    "sample": {
      "sent": [1, 2],
      "received": [2, 1],
      "visible": 2,
      "listeners": 0,
    },
    "goal": "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
  },
  631: {
    "sample": {
      "link": "/a",
      "after_login": "/a",
      "private_routes": ["/a"],
      "after_logout": ["/login"],
      "guarded": true,
    },
    "goal": "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
  },
  641: {
    "sample": {
      "frames": [
        {
          "focus": "city",
          "value": "Test",
          "scroll": 10,
          "rotation": 0,
          "columns": 1,
          "overflow": false,
        },
        {
          "focus": "city",
          "value": "Test",
          "scroll": 10,
          "rotation": 90,
          "columns": 2,
          "overflow": false,
        },
      ],
    },
    "goal": "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
  },
  651: {
    "sample": {
      "previous": "#000",
      "source": "#fff",
      "flutter": "#fff",
      "react": "#fff",
      "expected": ["hover"],
      "actual": ["hover"],
    },
    "goal": "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
  },
  661: {
    "sample": {
      "author": "a",
      "tester": "b",
      "expected": ["a", "b"],
      "actual": ["a", "b"],
      "reader": true,
      "blockers": 0,
    },
    "goal": "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
  },
  671: {
    "sample": {
      "orders": [
        {"lang": "ar", "minor": 199, "rtl": true, "overflow": false},
        {"lang": "de", "minor": 199, "rtl": false, "overflow": false},
        {"lang": "en", "minor": 199, "rtl": false, "overflow": false},
      ],
    },
    "goal": "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
  },
  681: {
    "sample": {
      "left": "a",
      "right": "b",
      "chosen": "ab",
      "restarted": "ab",
      "clients": ["a", "b"],
    },
    "goal": "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
  },
  691: {
    "sample": {
      "before": ["a", "b"],
      "after": ["b"],
      "detected": ["a"],
      "blocked": true,
      "clients": ["old", "new"],
    },
    "goal": "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
  },
  701: {
    "sample": {
      "full_ms": 100,
      "selected_ms": 30,
      "critical": false,
      "ran_full": true,
      "injected": true,
      "detected": true,
    },
    "goal": "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
  },
  711: {
    "sample": {
      "attempts": ["fail", "pass", "pass", "pass"],
      "required": 3,
      "cause": "timing",
    },
    "goal": "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
  },
  721: {
    "sample": {
      "box": {"left": 5, "right": 15, "top": 3, "bottom": 12},
      "pixels": [
        {"x": 6, "y": 4},
      ],
      "authorized": false,
      "updated": false,
    },
    "goal": "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
  },
  731: {
    "sample": {
      "budget_ms": 16,
      "regression": [
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        20,
        22,
      ],
      "repaired": [
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
        12,
      ],
    },
    "goal": "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
  },
  741: {
    "sample": {
      "start": 10,
      "end": 100,
      "update": 20,
      "failure": 30,
      "rechecked": 50,
      "before": "a",
      "after": "a",
    },
    "goal": "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
  },
  751: {
    "sample": {
      "sizes": ["small", "large"],
      "approved": true,
      "device_ok": true,
      "temporary_remaining": 0,
    },
    "goal": "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
  },
  761: {
    "sample": {
      "prefix": "/demo/",
      "old": "a",
      "target": "b",
      "assets": [
        {"path": "/demo/main.js", "version": "b"},
      ],
    },
    "goal": "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
  },
  771: {
    "sample": {
      "steps": ["install", "update", "uninstall", "restore"],
      "backup": "x",
      "restored": "x",
    },
    "goal": "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
  },
  781: {
    "sample": {
      "runs": [
        {
          "os": "linux",
          "user": "alice",
          "file": "notes",
          "before": "a",
          "after": "a",
        },
        {
          "os": "linux",
          "user": "bob",
          "file": "notes",
          "before": "a",
          "after": "a",
        },
        {
          "os": "macos",
          "user": "alice",
          "file": "notes",
          "before": "a",
          "after": "a",
        },
        {
          "os": "macos",
          "user": "bob",
          "file": "notes",
          "before": "a",
          "after": "a",
        },
      ],
    },
    "goal": "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
  },
  791: {
    "sample": {
      "required": ["web", "windows"],
      "results": [
        {"platform": "web", "fixture": "notes", "passed": true},
        {"platform": "windows", "fixture": "notes", "passed": true},
      ],
    },
    "goal": "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
  },
  801: {
    "sample": {
      "unclear_started": false,
      "approved": ["notes"],
      "executed": ["notes"],
    },
    "goal": "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
  },
  811: {
    "sample": {
      "allowed": ["read"],
      "extra": ["write"],
      "granted": ["read"],
      "used": ["read"],
    },
    "goal": "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
  },
  821: {
    "sample": {
      "limit": 30,
      "elapsed": 31,
      "child_pids_before": [42],
      "remaining_children": 0,
      "private_read": false,
      "other_read": false,
    },
    "goal": "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
  },
  831: {
    "sample": {
      "current": 2,
      "attempts": [
        {"generation": 2, "accepted": true},
        {"generation": 1, "accepted": false},
      ],
    },
    "goal": "A job survives a computer failure. Delayed results cannot replace current attempt.",
  },
  841: {
    "sample": {
      "first": ["a"],
      "second": ["b"],
      "third": ["a"],
      "first_end": 10,
      "second_start": 5,
      "integrated": 15,
      "third_start": 16,
    },
    "goal": "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
  },
  851: {
    "sample": {
      "previous": "a",
      "head": "b",
      "invalidated": true,
      "merged": [12],
      "planned": [13],
    },
    "goal": "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
  },
  861: {
    "sample": {
      "required": ["a", "b"],
      "candidate": "rc",
      "results": [
        {"package": "a", "candidate": "rc", "passed": true},
        {"package": "b", "candidate": "rc", "passed": true},
      ],
    },
    "goal": "A package update is not considered compatible until all affected consumers have tested the same candidate.",
  },
  871: {
    "sample": {
      "candidate": "1.0.0",
      "example_version": "1.0.0",
      "local": true,
      "tests": true,
      "published": false,
    },
    "goal": "A foreign example project can use the candidate locally. Publication remains a separate step.",
  },
  881: {
    "sample": {
      "trusted": ["team"],
      "files": [
        {
          "name": "app",
          "signer": "other",
          "sha": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
          "expected": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        },
      ],
      "reported": ["app"],
      "handed_over": false,
    },
    "goal": "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
  },
  891: {
    "sample": {
      "required": ["play", "apple"],
      "builds": [
        {"store": "play", "first": "a", "repeat": "a"},
        {"store": "apple", "first": "a", "repeat": "a"},
      ],
      "revoked_at": 15,
      "transfers": [10],
    },
    "goal": "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
  },
  901: {
    "sample": {
      "errors": 3,
      "sessions": 100,
      "threshold_percent": 2,
      "stopped": true,
      "previous_reads": true,
    },
    "goal": "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
  },
  911: {
    "sample": {
      "build": "rc",
      "symbols": "rc",
      "affected": ["a", "a", "b"],
      "sessions": 2,
      "before": 1,
      "after": 0,
    },
    "goal": "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
  },
  921: {
    "sample": {
      "approved": 10,
      "published": 11,
      "private_markers": ["internal"],
      "public_message": "maintenance",
    },
    "goal": "An internal failure appears only after release on the public side. Internal error messages remain private.",
  },
  931: {
    "sample": {
      "views": [
        {
          "role": "reader",
          "allowed": ["x"],
          "rows": [
            {"project": "x", "value": 10},
          ],
          "total": 10,
        },
        {
          "role": "operator",
          "allowed": ["y"],
          "rows": [
            {"project": "y", "value": 10},
          ],
          "total": 10,
        },
      ],
    },
    "goal": "Two roles see only permitted projects. Buzz and detail views match the visible data.",
  },
  941: {
    "sample": {
      "expected": ["a"],
      "rows": [
        {"id": "a", "baseline": 50, "work": 20, "wait": 10, "rework": 5},
      ],
      "claimed_saving": 15,
    },
    "goal": "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
  },
  951: {
    "sample": {
      "steps": ["failure", "guide", "fix", "verify"],
      "sdk": "3.41",
      "guide_sdk": "3.41",
      "assistance": 0,
    },
    "goal": "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
  },
  961: {
    "sample": {
      "pending": ["a", "b"],
      "restored": ["b", "a"],
      "triggered": ["a"],
    },
    "goal": "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
  },
  971: {
    "sample": {
      "samples": [
        {"mb": 40, "wait": 2, "failure": true},
        {"mb": 30, "wait": 1, "failure": false},
      ],
      "memory_limit": 50,
      "wait_limit": 3,
      "queue": ["a"],
      "reports": ["a"],
    },
    "goal": "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
  },
  981: {
    "sample": {
      "owner": "a",
      "reviewer": "b",
      "required": ["one", "two"],
      "supplied": ["one"],
      "blockers": 1,
      "recommended": false,
    },
    "goal": "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
  },
  991: {
    "sample": {
      "actor": "a",
      "reviewer": "b",
      "outcome": "release",
      "approved": ["web"],
      "records": [
        {
          "platform": "web",
          "reference": "demo",
          "limits": "test only",
          "rollback": "previous",
        },
      ],
      "unresolved": 0,
    },
    "goal": "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
  },
};
