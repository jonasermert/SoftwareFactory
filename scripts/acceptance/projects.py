"""Review protocol for the shared operations panel."""

BLOCKS = {
    541: ("A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.", "Exclude unversioned files and compare inventories before and after a second checkout."),
    551: ("A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.", "Demonstrate template version, colliding files, test results and local adjustment restoration."),
    561: ("A new feature can be created twice without overwriting existing classes or tests.", "Checking both architectural profiles. Show the diff after the second run and react to an already edited file."),
}

PHASES = [
    (541, 798, "Offering first recording without writing"),
    (542, 799, "Mark sub-projects and owners"),
    (543, 800, "Exclude non-versioned files"),
    (544, 801, "Represent legacy folder structures"),
    (545, 803, "Deviating entry points"),
    (546, 805, "Separate local configuration from source code"),
    (547, 808, "Submit Unknown Build Steps for Review"),
    (548, 812, "Derive minimal analysis order"),
    (549, 802, "Export targeted correction as a patch"),
    (550, 804, "Verify takeover by re-checkout"),
    (551, 807, "Recording template origin in the project"),
    (552, 810, "Read the version chain of the template"),
    (553, 806, "Show local deviations to the base"),
    (554, 809, "Differentiate between created and handwritten files"),
    (555, 811, "Three-way comparison for updates"),
    (556, 813, "Assign renamed source files"),
    (557, 814, "Interactively decide conflicts per file"),
    (558, 815, "Applying Migration to Disposable Copy"),
    (559, 816, "Run Widget Tests Before and After Update"),
    (560, 817, "Return to the previous template version"),
    (561, 818, "Transform technical terms into dart names"),
    (562, 819, "Derive module paths from architectural profile"),
    (563, 820, "Create repository contract with result types"),
    (564, 821, "Creating in-memory adapters with error paths"),
    (565, 822, "Create Riverpod Conditions for Charge and Error"),
    (566, 823, "GoRouter entry as a change"),
    (567, 824, "Reserve localization key"),
    (568, 825, "Create a Widget Test with Overwritten Provider"),
    (569, 826, "Report collisions before writing"),
    (570, 827, "Check second generator run for empty diff"),
]


def checks(number, title):
    trial, evidence = BLOCKS[number - (number - 1) % 10]
    return [f"{title} · Initial state and observed result", evidence, trial]


CASES = [dict(phase=n, issue=issue, title=title, checks=checks(n, title))
         for n, issue, title in PHASES]


def intake(before, after, clone, untracked, patch_valid):
    return dict(unchanged=before==after, reproducible=before==clone, isolated=untracked==0,
                patch=patch_valid)


def migration(expected, conflicts, before, after, restored, failed_tests):
    return dict(conflicts=bool(expected) and sorted(expected)==sorted(conflicts),
                upgraded=before!=after, rollback=restored==before, passed=failed_tests==0)


def feature(first, repeated, changed, overwritten, widget_passed):
    return dict(generated=bool(first), idempotent=first==repeated and changed==0,
                preserved=overwritten==0, widget=widget_passed)


TRIALS = {
    541:(intake,dict(before="tree-a",after="tree-a",clone="tree-a",untracked=0,patch_valid=True)),
    551:(migration,dict(expected=["lib/a.dart"],conflicts=["lib/a.dart"],before="v1",after="v2",
                        restored="v1",failed_tests=0)),
    561:(feature,dict(first="tree-a",repeated="tree-a",changed=0,overwritten=0,widget_passed=True)),
}
