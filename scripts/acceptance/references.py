"""Review protocol for the shared operations panel."""

BLOCKS = {
    501: ("Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.", "Two different host abbreviations, identical source states and all deviations with jurisdiction."),
    511: ("A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.", "With fresh account go to the first order. Then remove an SDK and check the indicated solution."),
    521: ("A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.", "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes."),
    531: ("Two projects with different Flutter versions run in parallel without global SDK change.", "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories."),
}

PHASES = [
    (501, 758, "Prioritize gaps from 208–500 by risk"),
    (502, 759, "Four project managers and test data set"),
    (503, 761, "Fix an existing Flutter app on a commit"),
    (504, 763, "Mirror a published Dart package locally"),
    (505, 766, "Choosing a monorepo with two consumers"),
    (506, 768, "Record a Windows app with offline mode"),
    (507, 760, "Capture SDK and host versions per project"),
    (508, 762, "Ensure measured values of the previous sequence"),
    (509, 765, "Start the same tests on a second host"),
    (510, 764, "Documenting deviations with responsible persons"),
    (511, 767, "Setup assistant for empty profiles"),
    (512, 769, "Show host capabilities before signing up"),
    (513, 771, "Explain SDK paths with version conflicts"),
    (514, 773, "Recognize project folders without write access"),
    (515, 775, "Bind project CLI to a verified path"),
    (516, 777, "Report missing package caches with size"),
    (517, 770, "Create a test profile with example data"),
    (518, 772, "Accompany the first order with help texts"),
    (519, 774, "Continue interrupted establishment"),
    (520, 776, "Watch initial setup with fresh account"),
    (521, 778, "Capture command capabilities per CLI version"),
    (522, 779, "Agree on machine-readable output scheme"),
    (523, 780, "Derive argument types from the command description"),
    (524, 781, "Show project and partial package before execution"),
    (525, 782, "Compare Dry-Run and Follow-Up"),
    (526, 784, "CLI events identified with order identifier"),
    (527, 786, "Recovering progress after the change of session"),
    (528, 788, "Passing on the break to the process tree"),
    (529, 791, "Translating return codes into action instructions"),
    (530, 795, "Joint contract tests for three surfaces"),
    (531, 783, "Recognize FVM configurations"),
    (532, 785, "Read SDK specifications from pubspec"),
    (533, 787, "Flutter revision with dart version pairing"),
    (534, 789, "Group installed SDKs by origin"),
    (535, 792, "Select Host Dependent Toolchains"),
    (536, 790, "Design lock file for tool stands"),
    (537, 794, "Create a project local environment for each run"),
    (538, 793, "Preventing Cache Conflicts Between SDK Stands"),
    (539, 796, "Change samples at older age"),
    (540, 797, "Compare Parallel Builds on Separate SDKs"),
]


def checks(number, title):
    trial, evidence = BLOCKS[number - (number - 1) % 10]
    return [f"{title} · Initial state and observed result", evidence, trial]


CASES = [dict(phase=n, issue=issue, title=title, checks=checks(n, title))
         for n, issue, title in PHASES]
