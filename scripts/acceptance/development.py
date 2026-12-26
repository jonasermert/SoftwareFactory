"""Review protocol for the shared operations panel."""

BLOCKS = {
    571: ("Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.", "Compare identifiers, endpoints, icons and access attempts with the demo profile."),
    581: ("After a change, the factory re-runs affected tests and discards outdated results on a branch change.", "Changed packages, tests achieved, file hash and the time of branch change."),
    591: ("A person can get from the issue to a reproducible patch on both surfaces and take it back completely.", "Identify issue, patch checksum, regression test and return to baseline on web and Windows."),
}

PHASES = [
    (571, 828, "Variant model with mandatory fields"),
    (572, 829, "Check environmental values without access data"),
    (573, 830, "Reading Android Flavors"),
    (574, 831, "Connect Apple schemes with variants"),
    (575, 833, "Setting Web Base Path per Deployment"),
    (576, 835, "Separate Windows product names and data paths"),
    (577, 837, "Invent variant-dependent icons"),
    (578, 839, "Highlighting endpoint changes in review"),
    (579, 841, "Stop Forbidden Combinations in Build"),
    (580, 832, "Checking the parallel installation of two variants"),
    (581, 834, "Observe file changes project-related"),
    (582, 836, "Exclude generated expenses from the Watcher"),
    (583, 838, "Combining rapid changes to a run"),
    (584, 840, "Limit analysis to modified packages"),
    (585, 842, "Extend test selection from Importgraph"),
    (586, 843, "Bind the result to the file status"),
    (587, 844, "Detecting branch changes during the run"),
    (588, 845, "Canceling obsolete tasks"),
    (589, 846, "Open the last error from editor position"),
    (590, 847, "Measure time until first feedback"),
    (591, 848, "Select a pilot order with observable benefits"),
    (592, 849, "Repeat initial error as a test"),
    (593, 850, "Confirming the scope of changes with project team"),
    (594, 851, "Feature isolated generate"),
    (595, 852, "Enable local adjustment of the patch"),
    (596, 853, "Check of two target platforms"),
    (597, 854, "Linking Order Report to Diff"),
    (598, 855, "Capture independent feedback"),
    (599, 856, "Testing the withdrawal in fresh copy"),
    (600, 857, "Evaluate pilot costs and open blockers"),
]


def checks(number, title):
    trial, evidence = BLOCKS[number - (number - 1) % 10]
    return [f"{title} · Initial state and observed result", evidence, trial]


CASES = [dict(phase=n, issue=issue, title=title, checks=checks(n, title))
         for n, issue, title in PHASES]


def variants(demo, production, demo_reads_production):
    return {**{field: demo[field].casefold() != production[field].casefold() for field in demo},
            "isolation": not demo_reads_production}


def cycle(events, debounce_ms, expected_tests, executed_tests, before, after, cancelled, accepted):
    ordered = sorted(events)
    windows = int(bool(ordered)) + sum(b-a > debounce_ms for a,b in zip(ordered, ordered[1:]))
    return dict(batched=len(events)>1 and windows == 1, tests=bool(expected_tests) and
                set(expected_tests) <= set(executed_tests), switched=before != after,
                stale_discarded=cancelled and not accepted)


def pilot(web, windows, initial, restored, red, green, blockers):
    return dict(patch=web == windows, rollback=initial == restored,
                regression=red > 0 and green == 0, unblocked=not blockers)


TRIALS = {
    571: (variants, dict(demo=dict(id="demo", endpoint="demo.invalid", icon="orange", storage="demo"),
                         production=dict(id="app", endpoint="app.invalid", icon="blue", storage="main"),
                         demo_reads_production=False)),
    581: (cycle, dict(events=[1, 25, 50], debounce_ms=100, expected_tests=["notes"],
                      executed_tests=["notes"], before="feature", after="main", cancelled=True, accepted=False)),
    591: (pilot, dict(web="patch-a", windows="patch-a", initial="head", restored="head",
                      red=1, green=0, blockers=0)),
}
