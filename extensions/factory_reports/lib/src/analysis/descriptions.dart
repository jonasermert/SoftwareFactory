part of '../../factory_reports.dart';

const reportGroups = {
  'reports0': "Tasks and dependencies",
  'reports1': "Maturity and throughput",
  'reports2': "CI demonstrations",
  'reports3': "Test and PR quality",
  'reports4': "Releases and change history",
  'reports5': "Time and cost",
  'reports6': "Testing machine and restart",
  'reports7': "Flutter project review",
  'reports8': "Portability of the Git tree",
  'reports9': "Integrity of the evidence",
};

const reportDescriptions = <int, ({String title, String goal, List<String> sources})>{
  101: (
    title: "Tasks without acceptance criteria",
    goal: "List open cards without a checklist by priority.",
    sources: ["tasks"],
  ),
  102: (
    title: "Dissolve blocking chains",
    goal: "For each blocked card, identify all unfinished direct and indirect predecessors.",
    sources: ["tasks"],
  ),
  103: (
    title: "Finding a critical path in the backlog",
    goal: "Determine the longest chain of still open tasks without time estimation.",
    sources: ["tasks"],
  ),
  104: (
    title: "Shortages due to common predecessors",
    goal: "Sort open predecessors by number of directly waiting tasks.",
    sources: ["tasks"],
  ),
  105: (
    title: "Overdue work by priority",
    goal: "Group maturities relative to UTC day and show default in days.",
    sources: ["tasks"],
  ),
  106: (
    title: "Workload per worker",
    goal: "Counting cards by worker and showing unassigned work separately.",
    sources: ["tasks"],
  ),
  107: (
    title: "Make sprint residues visible",
    goal: "Count open cards per milestone and unallocated remaining work.",
    sources: ["tasks"],
  ),
  108: (
    title: "Tasks covered multiple times",
    goal: "Grouping the same titles after normalization of capitalization and empty space.",
    sources: ["tasks"],
  ),
  109: (
    title: "Incomplete closeouts",
    goal: "Identify completed cards with open checklist points.",
    sources: ["tasks"],
  ),
  110: (
    title: "Order maturity of the backlog",
    goal: "Break down open cards for missing description, checklist and unfinished predecessors.",
    sources: ["tasks"],
  ),
  111: (
    title: "Waiting time before start",
    goal:
        "median and 95. Calculate percentile of waiting time for started runs.",
    sources: ["runs"],
  ),
  112: (
    title: "Long-distance tyres",
    goal: "Group confirmed step lengths and reference the slowest run.",
    sources: ["runs"],
  ),
  113: (
    title: "UTC-day flow rate",
    goal: "Count completed runs by end date and result.",
    sources: ["runs"],
  ),
  114: (
    title: "Queue age",
    goal: "Sort waiting and blocked runs by age and distinguish cause.",
    sources: ["runs"],
  ),
  115: (
    title: "Repetition rate per order",
    goal: "First runs and subsequent orders by card version.",
    sources: ["runs"],
  ),
  116: (
    title: "Success after repetition",
    goal: "Linking errors to the result of their direct successor.",
    sources: ["runs"],
  ),
  117: (
    title: "Determine the break point",
    goal: "Group aborted runs after the last confirmed test step.",
    sources: ["runs"],
  ),
  118: (
    title: "Processing time without queue",
    goal: "Compare duration between start and end by result.",
    sources: ["runs"],
  ),
  119: (
    title: "Reconstructing Parallelism",
    goal: "Determine maximum overlap of completed running intervals.",
    sources: ["runs"],
  ),
  120: (
    title: "Check time stamps for consistency",
    goal: "Show runs with reversed creation, start and end times.",
    sources: ["runs"],
  ),
  121: (
    title: "CI failures by workflow",
    goal: "Counting errors before the first step after workflow and attempt.",
    sources: ["ci"],
  ),
  122: (
    title: "Limiting First Faulty Job",
    goal: "Per attempt call all jobs with actually failed step and run identifier.",
    sources: ["ci"],
  ),
  123: (
    title: "Contradictions between CI attempts",
    goal: "Recognize different results over trials per workflow run and job.",
    sources: ["ci"],
  ),
  124: (
    title: "Evaluating CI restart",
    goal: "Compare the first and last attempt per job to a recovery.",
    sources: ["ci"],
  ),
  125: (
    title: "Coverage of the browser matrix",
    goal: "Name Missing or Failed Mandatory Browsers Per Commit.",
    sources: ["ci"],
  ),
  126: (
    title: "Matching container architectures",
    goal:
        "Compare AMD64 and ARM64 per commit with the last observed experiment.",
    sources: ["ci"],
  ),
  127: (
    title: "Publications skipped",
    goal: "Separate skipped publish jobs from the actual build result.",
    sources: ["ci"],
  ),
  128: (
    title: "Recognizing Incomplete Job Lists",
    goal: "Report empty or cut-off calls with run and attempt.",
    sources: ["ci"],
  ),
  129: (
    title: "CI-proof to local runs",
    goal: "Finding locally passed commits without a suitable successful CI attempt.",
    sources: ["ci", "runs"],
  ),
  130: (
    title: "Cross-platform CI view",
    goal: "Bring together web and Windows workflows with open or conflicting results.",
    sources: ["ci"],
  ),
  131: (
    title: "Percentage of error per test",
    goal:
        "Calculate errors, complete trials and percentage per test identifier.",
    sources: ["tests"],
  ),
  132: (
    title: "Small sample tests",
    goal: "Identify groups with less than three completed trials.",
    sources: ["tests"],
  ),
  133: (
    title: "Platform-specific test errors",
    goal: "Finding platforms with opposite stable results on the same commit and SDK.",
    sources: ["tests"],
  ),
  134: (
    title: "SDK-dependent regressions",
    goal: "Mark Contradictory Results per SDK with unchanged platform and SHA.",
    sources: ["tests"],
  ),
  135: (
    title: "Test Coverage Between Commits",
    goal: "Show test identifiers per platform and SDK only on one of the two selected commits.",
    sources: ["prs", "tests"],
  ),
  136: (
    title: "Reproducible test errors",
    goal: "Report at least three failures without success under the same conditions with references.",
    sources: ["tests"],
  ),
  137: (
    title: "Incomplete test runs",
    goal: "List abort and incomplete measurement by running characteristic.",
    sources: ["tests"],
  ),
  138: (
    title: "Test spread per project",
    goal: "Determine the number of comparable unstable groups per platform and SDK.",
    sources: ["tests"],
  ),
  139: (
    title: "PR coverage under the base",
    goal: "Sort comparable PRs by loss in percentage points.",
    sources: ["prs"],
  ),
  140: (
    title: "Recurrent PR findings",
    goal: "Bring together findings identifiers from at least two different PR heads.",
    sources: ["prs"],
  ),
  141: (
    title: "Open specification decisions",
    goal: "Per current order form showing the missing first decision.",
    sources: ["orders", "votes"],
  ),
  142: (
    title: "Open final reviews",
    goal: "List pending reviews with card identifier after released specification.",
    sources: ["orders", "votes"],
  ),
  143: (
    title: "Revisions per card",
    goal: "Revise decisions by level and map version.",
    sources: ["votes"],
  ),
  144: (
    title: "Duration between release stages",
    goal: "Measure time between specification and review per version.",
    sources: ["votes"],
  ),
  145: (
    title: "Check the four-eye principle",
    goal: "Compare historical decisions with the original export account and identify unexplained identities.",
    sources: ["authors", "votes"],
  ),
  146: (
    title: "Review without test reference",
    goal: "Find local review releases without usable test proof.",
    sources: ["votes"],
  ),
  147: (
    title: "Obsolete orders",
    goal: "Reconcile saved card revision with the current board level.",
    sources: ["orders", "tasks"],
  ),
  148: (
    title: "Decisions taken after the change of commit",
    goal: "List approved older stands with different current Git-SHA.",
    sources: ["orders", "votes"],
  ),
  149: (
    title: "Order changes by field",
    goal: "Changes in criteria, limits, scope and tests between successive versions shall include.",
    sources: ["orders"],
  ),
  150: (
    title: "Multiple linked source issues",
    goal: "Compile current orders of different cards for the same issue.",
    sources: ["orders"],
  ),
  151: (
    title: "Time prognosis against measurement",
    goal: "Compare estimates and seconds per completed run.",
    sources: ["runs", "usage"],
  ),
  152: (
    title: "Cost without measurement",
    goal: "Report orders settled at unknown cost by currency.",
    sources: ["usage"],
  ),
  153: (
    title: "Reservations without active running",
    goal: "Identify orphaned budget reservations including run ID.",
    sources: ["runs", "usage"],
  ),
  154: (
    title: "Lack of settlement after closure",
    goal: "Check completed started runs without a completed booking.",
    sources: ["runs", "usage"],
  ),
  155: (
    title: "Time spent on repetitions",
    goal: "Compare measured seconds for initial runs and repetitions per project.",
    sources: ["runs", "usage"],
  ),
  156: (
    title: "Cost share of failed runs",
    goal: "Evaluate written cents per currency and final state.",
    sources: ["runs", "usage"],
  ),
  157: (
    title: "Budget up to the warning threshold",
    goal: "Determine remaining time and cents until the first warning point.",
    sources: ["limits", "usage"],
  ),
  158: (
    title: "Time budget scope",
    goal: "Estimate the number of other similar runs from the median measured runtimes.",
    sources: ["limits", "usage"],
  ),
  159: (
    title: "Expenditure per carton",
    goal: "Bundle costs and open reservations per card, version and currency.",
    sources: ["runs", "usage"],
  ),
  160: (
    title: "Cost forecast for full queue",
    goal: "Setting up not yet reserved local git steps against available time.",
    sources: ["limits", "runs", "usage"],
  ),
  161: (
    title: "Test machine with last feedback",
    goal: "Show age and current status of active computers with unknown messages.",
    sources: ["nodes"],
  ),
  162: (
    title: "Capacity usable by architecture",
    goal: "Free confirmed places of fresh connected computers count by system and architecture.",
    sources: ["nodes", "pairs"],
  ),
  163: (
    title: "Individual failure points in the computer pool",
    goal: "Mark platforms with only one operational computer.",
    sources: ["nodes", "pairs"],
  ),
  164: (
    title: "SDK distribution in the computer pool",
    goal: "Compare versions per SDK and system with the number of computers.",
    sources: ["nodes"],
  ),
  165: (
    title: "Non-executable test actions",
    goal: "Detect missing action combinations in the pool for waiting orders.",
    sources: ["nodes", "pairs", "runs"],
  ),
  166: (
    title: "Occupation against reservations",
    goal: "Check registered free places and active reservations per computer.",
    sources: ["nodes", "runs"],
  ),
  167: (
    title: "Due reservations",
    goal:
        "Show time to expiration with separate states before and after start.",
    sources: ["runs"],
  ),
  168: (
    title: "Runs on revoked computers",
    goal: "Detecting active jobs without confirmed computer binding.",
    sources: ["pairs", "runs"],
  ),
  169: (
    title: "Unconfirmed adjustment",
    goal: "Mark completed external checks without confirmed removal of temporary copy.",
    sources: ["runs"],
  ),
  170: (
    title: "Backlog of unclear results",
    goal: "Group interrupted runs according to the available result, standstill and unexplained condition.",
    sources: ["runs"],
  ),
  171: (
    title: "Check Flutter assets for missing files",
    goal: "Check local files and folders declared in pubspec against the Git tree.",
    sources: ["files", "spec"],
  ),
  172: (
    title: "Checking font files in the Flutter Manifesto",
    goal: "Name missing font assets per family.",
    sources: ["files", "spec"],
  ),
  173: (
    title: "Recognize double-lettered sections",
    goal: "Detecting Collisions from Family, Weight and Style.",
    sources: ["spec"],
  ),
  174: (
    title: "Invent Flutter Platform Folders",
    goal: "Vorhandene Zielplattformen an charakteristischen Projekteinstiegen erkennen.",
    sources: ["files"],
  ),
  175: (
    title: "Mapping Flutter test species",
    goal: "test files in test and integration_test getrennt erfassen.",
    sources: ["files"],
  ),
  176: (
    title: "Check package examples for completeness",
    goal: "For Flutter packages Manifest, Entry and own tests of the example check.",
    sources: ["files", "spec"],
  ),
  177: (
    title: "Detect local packet sources before handover",
    goal: "Report path dependencies in regular and development dependencies without path indication.",
    sources: ["spec"],
  ),
  178: (
    title: "Detecting persistent packet overrides",
    goal: "View overrides in the main manifest and separate override file together.",
    sources: ["files", "spec"],
  ),
  179: (
    title: "Determining missing version limits",
    goal: "List dependencies without borders or with any separate from SDK sources.",
    sources: ["spec"],
  ),
  180: (
    title: "Check app metadata before packet delivery",
    goal: "Check version, SDK specification and publish protection of the app manifest.",
    sources: ["files", "spec"],
  ),
  181: (
    title: "Check capitalization of file names",
    goal: "Finding file paths that collide on systems without capitalization.",
    sources: ["files"],
  ),
  182: (
    title: "Unicode Collisions in the Git Tree",
    goal: "Compare file names after NFC normalization.",
    sources: ["files"],
  ),
  183: (
    title: "Checking Windows-compatible path segments",
    goal: "Report reserved device names and unauthorized end characters.",
    sources: ["files"],
  ),
  184: (
    title: "Localize deep directory structures",
    goal: "Longest relative paths and risk points over 200 Show signs.",
    sources: ["files"],
  ),
  185: (
    title: "Recognize versioned build outputs",
    goal:
        "Checked-in Flutter, Gradle and Node build directories by area count.",
    sources: ["files"],
  ),
  186: (
    title: "Localize large git objects",
    goal: "Determine files over five MiB by size with relative path.",
    sources: ["files"],
  ),
  187: (
    title: "Recognizing double binary resources",
    goal: "Group images and fonts with the same Git object identifier and identify redundant bytes.",
    sources: ["files"],
  ),
  188: (
    title: "Inventory Symbolic Links Before Porting",
    goal: "Show Git link entries without reading the destination paths.",
    sources: ["files"],
  ),
  189: (
    title: "Reconcile submodules and declaration",
    goal: "Match Gitlinks with existing .gitmodules file and report unclear assignment.",
    sources: ["files"],
  ),
  190: (
    title: "Shares of file types at the checkout",
    goal: "After completion, calculate grouped file number and byte portions for port planning.",
    sources: ["files"],
  ),
  191: (
    title: "Contracts without a valid commitment",
    goal: "Check job SHA and stored content digest against the scheme.",
    sources: ["orders"],
  ),
  192: (
    title: "Examining orphaned decisions",
    goal: "Finding decisions with missing version or different checksum.",
    sources: ["orders", "votes"],
  ),
  193: (
    title: "Reconciliation of run and order",
    goal: "Compare the order digest and commit of each run with the corresponding version.",
    sources: ["orders", "runs"],
  ),
  194: (
    title: "Missing steps in successful runs",
    goal: "Check the success status against all required step results.",
    sources: ["runs"],
  ),
  195: (
    title: "Recognising invalid subsequent contracts",
    goal: "Detecting missing parent runs, self-referencing and deviating card bindings.",
    sources: ["runs"],
  ),
  196: (
    title: "Repetition chain circles",
    goal:
        "Localize cyclic references for follow-up orders without endless loop.",
    sources: ["runs"],
  ),
  197: (
    title: "Recalculate environmental checksums",
    goal: "Re-forming the checksum of stored tread profiles and identifying unknown profiles.",
    sources: ["runs"],
  ),
  198: (
    title: "Reconciling transmission receipts",
    goal: "Compare completed computer runs with stored result receipt.",
    sources: ["receipts", "runs"],
  ),
  199: (
    title: "Time sequence of test steps",
    goal:
        "Detect missing or backward-running intervals within completed steps.",
    sources: ["runs"],
  ),
  200: (
    title: "Bundling project-wide integrity report",
    goal: "findings from 191–199 Bring together the rule number, affected identifiers and checksum.",
    sources: ["orders", "votes", "runs", "receipts"],
  ),
};
