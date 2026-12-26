CASES = [
  {
    "phase": 44,
    "issue": 77,
    "title": "Self-Hosting on Raspberry Pi and Windows Officially Decline",
    "checks": [
      "Launch the web dashboard on an ARM64 Raspberry Pi and on AMD64 with persistent volume. Check login, status and board after restart.",
      "Document on a fresh Windows profile installation, login, local test run, restart and recovery sample.",
      "Show results in acceptance overview separately according to commit and architecture. Unchecked platforms remain open."
    ]
  },
  {
    "phase": 53,
    "issue": 86,
    "title": "Show worker steps and runtimes in a timeline",
    "checks": [
      "A stable run ID connects the job, worker, start, end and result of each step. Double events are brought together.",
      "Web and Windows show a filterable timeline with parallel steps, waiting time and jump to the associated test report. Interruptions remain recognizable as gaps.",
      "After a connection is terminated, the last known event continues. Older reports without detailed events remain readable in the running history."
    ]
  },
  {
    "phase": 54,
    "issue": 87,
    "title": "Checking runtime and cost budgets before the start",
    "checks": [
      "Admins can set time limits and cost limits per project with warning threshold. Estimates, measured values and missing data remain distinguishable.",
      "Before the start, the queue takes into account current reservations. When the actual use is completed, it is recorded exactly once. Different currencies remain separate.",
      "Web and Windows Show Remaining Budgets and the Reason for a Stopped Launch. Changes to Limits are Logged."
    ]
  },
  {
    "phase": 55,
    "issue": 88,
    "title": "Unstable tests and recurring errors",
    "checks": [
      "Results are grouped by test identifier, commit, platform and SDK. Different environments or incomplete runs do not distort the evaluation.",
      "Only conflicting results under comparable conditions are labeled as potentially unstable. Number and references remain traceable.",
      "Web and Windows show affected tests and allow you to preview a linked local task. Repeated takeover does not create duplicates."
    ]
  },
  {
    "phase": 56,
    "issue": 89,
    "title": "Evaluate quality changes per pull request",
    "checks": [
      "Reports are bound to Base and Head SHA. The view reveals new and fixed findings, changes in test coverage, and potentially unstable tests.",
      "If there are missing or incomparable measurements, an open test point appears. A new head invalidates the previous assessment.",
      "The Sharing Center in Web and Windows shows the applied project rules and links to the relevant evidence. A local Markdown report is exportable."
    ]
  },
  {
    "phase": 57,
    "issue": 90,
    "title": "Coordinate cross-project changes as a campaign",
    "checks": [
      "Web and Windows read the campaign manifest and visualize order, target industries, pull requests and blocked steps. An accessible list view complements the graph.",
      "A pre-check detects cycles, unknown projects, obsolete commits and missing reviews. Participants only see released projects.",
      "For the next permitted step, a test task can be prepared. After a changed predecessor, affected decisions are re-evaluated."
    ]
  },
  {
    "phase": 58,
    "issue": 91,
    "title": "Bundle release evidence and parts list per artifact",
    "checks": [
      "Release Manager creates a versioned manifest with commit, tool versions, target platform, SHA-256, Test reports and a package parts list from the available lock files.",
      "An offline check with the CLI detects changed files, missing proof and deviating commits. Missing metadata is explicitly identified.",
      "Web and Windows show the verification status and offer a cleaned export. If the artifact is changed, the existing release expires."
    ]
  },
  {
    "phase": 59,
    "issue": 92,
    "title": "Coupled pilot run with demobutton and demoexpenses",
    "checks": [
      "First check demobutton and then demoexpenses according to current manifest. Before each step, match issue, specification, target branch and tested SHA.",
      "For each pilot, the worker history, regression test, independent review, manual interventions and measured or unknown costs are logged. Web and Windows show the same decision.",
      "A deliberately outdated proof stops the subsequent step. Only after valid re-assessment will the acceptance continue. Lack of external requirements remains open."
    ]
  },
  {
    "phase": 60,
    "issue": 93,
    "title": "Release decision for Software Factory 2.0 Stable prepare",
    "checks": [
      "A Matrix Binds Browser, macOS, Windows, Raspberry Pi, Docker, Warp and Pilot Campaign to Same Candidate. Missing, old and simulated evidence does not count as passed.",
      "CLI, Web and Windows show the same open points. For each obstacle, cause, next test step and related issue are documented.",
      "Release Notes, Upgrade Guide, Tested Way Back and Checksums are available. A responsible person documents the decision with time, commit and reasoning."
    ]
  },
  {
    "phase": 61,
    "issue": 104,
    "title": "Detect GitHub Actions failures before first test step",
    "checks": [
      "Workflow, attempt, commit and job status are combined read-wise. A failed job without a started step gets its own status.",
      "Web and Windows show the first step actually executed, the available GitHub message and the link to the run. Without diagnosis, the cause remains unknown.",
      "A skipped release, an ongoing queue and a fancy runner do not count as a test error or a passed exam."
    ]
  },
  {
    "phase": 62,
    "issue": 105,
    "title": "Compare Local and Hosted Exams Per Commit",
    "checks": [
      "A matrix maps local reports and GitHub jobs by commit, platform, architecture, test type and origin.",
      "Contradictions remain visible next to each other. QEMU, virtual machines and physical devices are separately identified.",
      "Web, Windows and CLI issue the same open obligations and link to the respective sources."
    ]
  },
  {
    "phase": 63,
    "issue": 106,
    "title": "Select missing test steps specifically for repetition",
    "checks": [
      "A preview lists reusable evidence, steps required again, expected duration and known costs.",
      "Before confirmation, commit, test environment and releases are compared. Changed Entries reject the selection.",
      "Web and Windows generate exactly one linked follow-up order for the local queue. The original history is preserved."
    ]
  },
  {
    "phase": 64,
    "issue": 107,
    "title": "Versioning test environments and explaining differences",
    "checks": [
      "A versioned profile captures the operating system, architecture, SDK and tool versions as well as checksums of relevant lock files.",
      "Two profiles can be compared field-wise in Web and Windows. The CLI exports the same data without absolute paths or access data.",
      "The comparison view highlights missing information and explains which deviations prevent the reuse of a test."
    ]
  },
  {
    "phase": 65,
    "issue": 108,
    "title": "Locally reproduce a failed test run",
    "checks": [
      "A package contains order revision, commit, environment profile, check step and corrected error reference including checksums.",
      "The CLI checks the package in advance and reports missing conditions. The local test starts only after explicit selection of a registered action.",
      "Web and Windows Compare Origin and Repetition Based on Misrecognition and Result. A deviant environment is made visible."
    ]
  },
  {
    "phase": 66,
    "issue": 109,
    "title": "Testing machine and managing its capabilities in a local directory",
    "checks": [
      "Administrators can register, pause and remove test computers. Each entry has a stable identifier and a project release.",
      "Web and Windows show architecture, available SDKs, supported actions, free spaces and the time of last feedback.",
      "Obsolete or unchecked information excludes a computer from the selection. CLI declares missing skills per order."
    ]
  },
  {
    "phase": 67,
    "issue": 110,
    "title": "Connecting test computers with temporary registration",
    "checks": [
      "An administrator generates a short-lived invitation for exactly one computer and defined projects. The acceptance is confirmed by both sides.",
      "Reused and expired invitations will be rejected. After revocation, further searches and transmission of results are blocked.",
      "Management in Web and Windows shows connection status and cleaned audit records. Login data does not appear in URLs or reports."
    ]
  },
  {
    "phase": 68,
    "issue": 111,
    "title": "Assigning test orders to the platform and capacity",
    "checks": [
      "A preview identifies suitable calculators and explains exclusions based on project, architecture, SDK, free spaces and budget.",
      "The selected computer reserves the order for a limited period of time. Two simultaneous calls result in a single valid allocation.",
      "Web and Windows show owners of the reservation, expiration time and waiting status. An expired order with an unclear start is stopped for inspection."
    ]
  },
  {
    "phase": 69,
    "issue": 112,
    "title": "Checking orders in separate working copies and returning results",
    "checks": [
      "The computer checks the shared commit in a separate checkout and leaves the developer’s work tree untouched.",
      "Result, Run ID, Computer Identifier, Environment and Artifact Checksum are transmitted together. Wrong assignments or damaged files are rejected.",
      "Web and Windows show cleaned results as well as pending cleanup steps. Remove temporary files created exclusively by the run."
    ]
  },
  {
    "phase": 70,
    "issue": 113,
    "title": "Distributed tests in case of failures safely continue",
    "checks": [
      "The computer buffers unconfirmed events and results with stable identifiers. After reconnection, only missing data is submitted.",
      "Termination requests, completed steps and delayed results are merged according to documented rules. Unclear conditions remain open.",
      "Web and Windows show the last confirmed action and offer a verified takeover or a new run with justification."
    ]
  },
  {
    "phase": 76,
    "issue": 119,
    "title": "Manage Flutter test equipment and simulators project-related",
    "checks": [
      "The device overview distinguishes Android devices, emulators, iOS-Simulators and real iOS-Devices including operating system, screen class and availability.",
      "Web and Windows show pseudonymous identifiers, associated test computers and supported test types. Serial numbers and private device names remain local.",
      "A device can be reserved for a project and released again. Separate or unauthorized devices are not selectable."
    ]
  },
  {
    "phase": 77,
    "issue": 120,
    "title": "Running Flutter Integration Tests as a Device Matrix",
    "checks": [
      "A project profile assigns existing integration tests to suitable devices, operating system versions and screen sizes.",
      "Before launch, the preview shows available and missing combinations as well as the equipment requirements. Each matrix entry receives its own run ID.",
      "Web and Windows show results per combination. Missing mandatory devices and cancelled tests prevent a complete success status."
    ]
  },
  {
    "phase": 78,
    "issue": 121,
    "title": "Test Flutter-Golden Tests with Visual Difference",
    "checks": [
      "Reference image, current image and difference are bound to widget, commit, renderer, fonts and resolution.",
      "Web and Windows provide synchronized magnification, a textual summary of the deviation and a comparison of affected image areas.",
      "New reference images require a reasoned individual confirmation. If the input is changed or if the reference is missing, the test remains open."
    ]
  },
  {
    "phase": 79,
    "issue": 122,
    "title": "Systematic testing of accessibility and responsive layouts",
    "checks": [
      "Test profiles combine narrow and wide windows, high text scaling, bright and dark modes, and portrait and landscape format.",
      "Tests capture overflowing content, missing semantic labels, focus order and too small control areas with references.",
      "Web and Windows separate automated findings from manual screen reader exams. For a finding, a linked local map can be prepared."
    ]
  },
  {
    "phase": 80,
    "issue": 123,
    "title": "Compare start time, image setup and memory consumption of Flutter apps",
    "checks": [
      "A defined scenario captures cold start, frame times and memory values in the appropriate build mode. Measurement method, device and sample size are stored.",
      "Comparisons only take into account suitable devices, scenarios and build modes. The warm-up phase, scatter and missing measurements are visible.",
      "Web and Windows show median, high percentiles and deviation from reference. Project-related limits are explained with the measured values."
    ]
  },
  {
    "phase": 82,
    "issue": 125,
    "title": "Compare public Dart APIs between two versions",
    "checks": [
      "A version extract captures publicly exported types, constructors, methods, parameters and return types per library.",
      "Comparison distinguishes additions, removed symbols and potentially incompatible signature changes. Unclear cases require manual testing.",
      "Web and Windows link to base and head sites. The CLI creates a cleaned report with instructions on the choice of version."
    ]
  },
  {
    "phase": 83,
    "issue": 126,
    "title": "Testing package changes against affected consumers",
    "checks": [
      "A preview identifies affected consumers, package commit, destination scores, temporary overrides and planned tests.",
      "The factory uses isolated working copies for reference and candidate runs. The original manifests and lock files remain unchanged.",
      "Web and Windows assign errors to the respective consumer and distinguish existing errors from newly occurring regressions."
    ]
  },
  {
    "phase": 84,
    "issue": 127,
    "title": "Flutter and Dart SDK upgrades in a version matrix",
    "checks": [
      "Project profiles name reference SDK, candidate and supported minimum version. Missing installations are displayed before the run.",
      "Each SDK will run packet resolution, analysis, tests and agreed builds separately. Caches and lock files must not affect other runs.",
      "Web and Windows show the first deviant level, changed dependencies and incompatible projects. The CLI exports the Matrix."
    ]
  },
  {
    "phase": 88,
    "issue": 131,
    "title": "Linking review notes to specific code changes",
    "checks": [
      "Local annotations reference repository, base and head SHA, file, diff page and row area.",
      "Web and Windows support answers, completion and reopening. Unclearly relatable comments are marked as obsolete on a new head.",
      "The release summary separates open mandatory findings from indications. A decision refers to the tested status and the associated threads."
    ]
  },
  {
    "phase": 90,
    "issue": 133,
    "title": "Introduce personal inbox for queries and clearances",
    "checks": [
      "The inbox bundles assigned reviews, open queries and expiring exceptions with maturity, source and direct entry.",
      "Read, deferred and done are stored per account. Double events appear once. A new revision can reopen a completed operation.",
      "Web and Windows show the same entries and counters. When project access is withdrawn, content and references also disappear from local cache storage."
    ]
  },
  {
    "phase": 91,
    "issue": 134,
    "title": "Set availability targets and error budgets for factory services",
    "checks": [
      "Per service, measurement window, target value, minimum data volume and handling of announced maintenance can be defined.",
      "Evaluation separates successful, failed and missing measurements. Remaining budget and calculation path are traceable for the selected period.",
      "Web and Windows show trends, current deviations and affected running IDs. The public status page contains only shared aggregated values."
    ]
  },
  {
    "phase": 92,
    "issue": 135,
    "title": "Manage disruptions with time, actions and status messages",
    "checks": [
      "An incident includes affected components, severity, responsible, timestamps and the conditions investigation, cause detected, observation and corrected.",
      "Web and Windows Separate Internal Notes from a Public Report Draft. The status page only expressly shares texts.",
      "The degree generates a local follow-up with duration, impact and related follow-up. Multiple messages can be compiled in a traceable manner."
    ]
  },
  {
    "phase": 93,
    "issue": 136,
    "title": "Control storage and record keeping",
    "checks": [
      "An inventory grouped file sets and sizes by project, type, age and purpose. Free memory and measurement time are visible.",
      "A preview lists candidates, expected space gain and protected files. Active runs, relapse copies and still referenced releases remain protected.",
      "Only admins are allowed to confirm an unchanged selection. Web and Windows Actually Log Removed and Skipped Files Separately."
    ]
  },
  {
    "phase": 94,
    "issue": 137,
    "title": "Prepare complete profile restart with restart sample",
    "checks": [
      "A manifest captures board, order forms, settings, status history and selected evidence with scheme, size and checksum. The data omitted are named.",
      "An isolated import sample compares source and target stock and indicates newly assigned working copies, computers and registrations.",
      "Web and Windows show the test results. The CLI creates a relocation plan with return. The destination host starts with paused queue and invalid alt sessions."
    ]
  },
  {
    "phase": 95,
    "issue": 138,
    "title": "Sampling of operational failures in an isolated test environment",
    "checks": [
      "Predefined local scenarios simulate an unreachable API, interrupted result transfer, limited memory and a stopped test computer.",
      "Each sample records expected behaviour, actual restart time, last checked status and remaining deviations.",
      "Web and Windows show comparison and follow-up measures. The CLI checks that no duplicate orders, lost cards or unexpected releases have arisen."
    ]
  },
  {
    "phase": 96,
    "issue": 139,
    "title": "Adding new projects to the factory with a guided sample",
    "checks": [
      "The preview identifies from the selected checkout project type, package folder, SDK boundaries, test options and dependencies. Uncertain assignments require a choice.",
      "Web and Windows guide through responsibilities, testing environment and initial job simulation. A comparison shows all planned changes to the project profile.",
      "The CLI validates the proposed profile and an isolated reference run. Only after confirmation will the profile be taken over. A termination does not leave a partial registration."
    ]
  },
  {
    "phase": 97,
    "issue": 140,
    "title": "Remove a full Flutter job on multiple target devices",
    "checks": [
      "For a shared Flutter app, a small UI job with testable criteria, device profiles and immutable output is selected.",
      "The run combines worker handovers, integration tests, image comparison, accessibility and performance with the same tested app commit.",
      "Web and Windows show deviations as well as the final human evaluation. Missing equipment or unexecuted tests remain explicitly open."
    ]
  },
  {
    "phase": 98,
    "issue": 141,
    "title": "Acceptance a real package migration across multiple consumers",
    "checks": [
      "A separate package and at least two consumers actually affected are selected based on the dependency catalogue. Missing suitable consumers are documented as an obstacle.",
      "The pilot campaign links API difference, SDK matrix, migration tasks and independent reviews with the respective commits.",
      "Web and Windows show reference and candidate results per consumer. An intentionally outdated proof stops the subsequent step until a new check is available."
    ]
  },
  {
    "phase": 99,
    "issue": 142,
    "title": "Test the operations manual and handover to a second operator",
    "checks": [
      "A versioned manual combines installation, rights granting, test computer, job, review, fault diagnosis, backup and restart with verifiable results.",
      "A second person performs the core processes in a fresh test profile. Assistance, time requirements, deviations and unclear steps are recorded.",
      "Web and Windows link from the affected views to the appropriate instructions. Open obstacles are given to responsible persons and follow-up steps."
    ]
  },
  {
    "phase": 100,
    "issue": 143,
    "title": "Total phase acceptance 61–99 Documenting the next release decision",
    "checks": [
      "A matrix orders each phase of 61 until 99 the issue, the implementation status, the relevant evidence and still open restrictions. Missing or outdated evidence remains visible.",
      "CLI, Web and Windows compare the candidate with the starting point from phase 60 The test duration, stability, manual interventions and available cost values. Incomparable data are reported.",
      "The responsible person documents release or deferral with commit, justification, residual risks and return. The final report contains priority follow-up topics for the next roadmap."
    ]
  }
]
