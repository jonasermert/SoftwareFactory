part of '../../factory_reports.dart';

// Issue numbers, titles and test criteria from the migration baseline.
// Data only. Changes invalidate the corresponding evidence contract hash.
const acceptancePacks = {
  "proof_hosts": {
    "title": "Acceptance · Operation and equipment 44–100",
    "cases": [
      {
        "phase": 44,
        "issue": 77,
        "title": "Self-Hosting on Raspberry Pi and Windows Officially Decline",
        "checks": [
          "Launch the web dashboard on an ARM64 Raspberry Pi and on AMD64 with persistent volume. Check login, status and board after restart.",
          "Document on a fresh Windows profile installation, login, local test run, restart and recovery sample.",
          "Show results in acceptance overview separately according to commit and architecture. Unchecked platforms remain open.",
        ],
      },
      {
        "phase": 53,
        "issue": 86,
        "title": "Show worker steps and runtimes in a timeline",
        "checks": [
          "A stable run ID connects the job, worker, start, end and result of each step. Double events are brought together.",
          "Web and Windows show a filterable timeline with parallel steps, waiting time and jump to the associated test report. Interruptions remain recognizable as gaps.",
          "After a connection is terminated, the last known event continues. Older reports without detailed events remain readable in the running history.",
        ],
      },
      {
        "phase": 54,
        "issue": 87,
        "title": "Checking runtime and cost budgets before the start",
        "checks": [
          "Admins can set time limits and cost limits per project with warning threshold. Estimates, measured values and missing data remain distinguishable.",
          "Before the start, the queue takes into account current reservations. When the actual use is completed, it is recorded exactly once. Different currencies remain separate.",
          "Web and Windows Show Remaining Budgets and the Reason for a Stopped Launch. Changes to Limits are Logged.",
        ],
      },
      {
        "phase": 55,
        "issue": 88,
        "title": "Unstable tests and recurring errors",
        "checks": [
          "Results are grouped by test identifier, commit, platform and SDK. Different environments or incomplete runs do not distort the evaluation.",
          "Only conflicting results under comparable conditions are labeled as potentially unstable. Number and references remain traceable.",
          "Web and Windows show affected tests and allow you to preview a linked local task. Repeated takeover does not create duplicates.",
        ],
      },
      {
        "phase": 56,
        "issue": 89,
        "title": "Evaluate quality changes per pull request",
        "checks": [
          "Reports are bound to Base and Head SHA. The view reveals new and fixed findings, changes in test coverage, and potentially unstable tests.",
          "If there are missing or incomparable measurements, an open test point appears. A new head invalidates the previous assessment.",
          "The Sharing Center in Web and Windows shows the applied project rules and links to the relevant evidence. A local Markdown report is exportable.",
        ],
      },
      {
        "phase": 57,
        "issue": 90,
        "title": "Coordinate cross-project changes as a campaign",
        "checks": [
          "Web and Windows read the campaign manifest and visualize order, target industries, pull requests and blocked steps. An accessible list view complements the graph.",
          "A pre-check detects cycles, unknown projects, obsolete commits and missing reviews. Participants only see released projects.",
          "For the next permitted step, a test task can be prepared. After a changed predecessor, affected decisions are re-evaluated.",
        ],
      },
      {
        "phase": 58,
        "issue": 91,
        "title": "Bundle release evidence and parts list per artifact",
        "checks": [
          "Release Manager creates a versioned manifest with commit, tool versions, target platform, SHA-256, Test reports and a package parts list from the available lock files.",
          "An offline check with the CLI detects changed files, missing proof and deviating commits. Missing metadata is explicitly identified.",
          "Web and Windows show the verification status and offer a cleaned export. If the artifact is changed, the existing release expires.",
        ],
      },
      {
        "phase": 59,
        "issue": 92,
        "title": "Coupled pilot run with demobutton and demoexpenses",
        "checks": [
          "First check demobutton and then demoexpenses according to current manifest. Before each step, match issue, specification, target branch and tested SHA.",
          "For each pilot, the worker history, regression test, independent review, manual interventions and measured or unknown costs are logged. Web and Windows show the same decision.",
          "A deliberately outdated proof stops the subsequent step. Only after valid re-assessment will the acceptance continue. Lack of external requirements remains open.",
        ],
      },
      {
        "phase": 60,
        "issue": 93,
        "title": "Release decision for Software Factory 2.0 Stable prepare",
        "checks": [
          "A Matrix Binds Browser, macOS, Windows, Raspberry Pi, Docker, Warp and Pilot Campaign to Same Candidate. Missing, old and simulated evidence does not count as passed.",
          "CLI, Web and Windows show the same open points. For each obstacle, cause, next test step and related issue are documented.",
          "Release Notes, Upgrade Guide, Tested Way Back and Checksums are available. A responsible person documents the decision with time, commit and reasoning.",
        ],
      },
      {
        "phase": 61,
        "issue": 104,
        "title": "Detect GitHub Actions failures before first test step",
        "checks": [
          "Workflow, attempt, commit and job status are combined read-wise. A failed job without a started step gets its own status.",
          "Web and Windows show the first step actually executed, the available GitHub message and the link to the run. Without diagnosis, the cause remains unknown.",
          "A skipped release, an ongoing queue and a fancy runner do not count as a test error or a passed exam.",
        ],
      },
      {
        "phase": 62,
        "issue": 105,
        "title": "Compare Local and Hosted Exams Per Commit",
        "checks": [
          "A matrix maps local reports and GitHub jobs by commit, platform, architecture, test type and origin.",
          "Contradictions remain visible next to each other. QEMU, virtual machines and physical devices are separately identified.",
          "Web, Windows and CLI issue the same open obligations and link to the respective sources.",
        ],
      },
      {
        "phase": 63,
        "issue": 106,
        "title": "Select missing test steps specifically for repetition",
        "checks": [
          "A preview lists reusable evidence, steps required again, expected duration and known costs.",
          "Before confirmation, commit, test environment and releases are compared. Changed Entries reject the selection.",
          "Web and Windows generate exactly one linked follow-up order for the local queue. The original history is preserved.",
        ],
      },
      {
        "phase": 64,
        "issue": 107,
        "title": "Versioning test environments and explaining differences",
        "checks": [
          "A versioned profile captures the operating system, architecture, SDK and tool versions as well as checksums of relevant lock files.",
          "Two profiles can be compared field-wise in Web and Windows. The CLI exports the same data without absolute paths or access data.",
          "The comparison view highlights missing information and explains which deviations prevent the reuse of a test.",
        ],
      },
      {
        "phase": 65,
        "issue": 108,
        "title": "Locally reproduce a failed test run",
        "checks": [
          "A package contains order revision, commit, environment profile, check step and corrected error reference including checksums.",
          "The CLI checks the package in advance and reports missing conditions. The local test starts only after explicit selection of a registered action.",
          "Web and Windows Compare Origin and Repetition Based on Misrecognition and Result. A deviant environment is made visible.",
        ],
      },
      {
        "phase": 66,
        "issue": 109,
        "title": "Testing machine and managing its capabilities in a local directory",
        "checks": [
          "Administrators can register, pause and remove test computers. Each entry has a stable identifier and a project release.",
          "Web and Windows show architecture, available SDKs, supported actions, free spaces and the time of last feedback.",
          "Obsolete or unchecked information excludes a computer from the selection. CLI declares missing skills per order.",
        ],
      },
      {
        "phase": 67,
        "issue": 110,
        "title": "Connecting test computers with temporary registration",
        "checks": [
          "An administrator generates a short-lived invitation for exactly one computer and defined projects. The acceptance is confirmed by both sides.",
          "Reused and expired invitations will be rejected. After revocation, further searches and transmission of results are blocked.",
          "Management in Web and Windows shows connection status and cleaned audit records. Login data does not appear in URLs or reports.",
        ],
      },
      {
        "phase": 68,
        "issue": 111,
        "title": "Assigning test orders to the platform and capacity",
        "checks": [
          "A preview identifies suitable calculators and explains exclusions based on project, architecture, SDK, free spaces and budget.",
          "The selected computer reserves the order for a limited period of time. Two simultaneous calls result in a single valid allocation.",
          "Web and Windows show owners of the reservation, expiration time and waiting status. An expired order with an unclear start is stopped for inspection.",
        ],
      },
      {
        "phase": 69,
        "issue": 112,
        "title":
            "Checking orders in separate working copies and returning results",
        "checks": [
          "The computer checks the shared commit in a separate checkout and leaves the developer’s work tree untouched.",
          "Result, Run ID, Computer Identifier, Environment and Artifact Checksum are transmitted together. Wrong assignments or damaged files are rejected.",
          "Web and Windows show cleaned results as well as pending cleanup steps. Remove temporary files created exclusively by the run.",
        ],
      },
      {
        "phase": 70,
        "issue": 113,
        "title": "Distributed tests in case of failures safely continue",
        "checks": [
          "The computer buffers unconfirmed events and results with stable identifiers. After reconnection, only missing data is submitted.",
          "Termination requests, completed steps and delayed results are merged according to documented rules. Unclear conditions remain open.",
          "Web and Windows show the last confirmed action and offer a verified takeover or a new run with justification.",
        ],
      },
      {
        "phase": 76,
        "issue": 119,
        "title": "Manage Flutter test equipment and simulators project-related",
        "checks": [
          "The device overview distinguishes Android devices, emulators, iOS-Simulators and real iOS-Devices including operating system, screen class and availability.",
          "Web and Windows show pseudonymous identifiers, associated test computers and supported test types. Serial numbers and private device names remain local.",
          "A device can be reserved for a project and released again. Separate or unauthorized devices are not selectable.",
        ],
      },
      {
        "phase": 77,
        "issue": 120,
        "title": "Running Flutter Integration Tests as a Device Matrix",
        "checks": [
          "A project profile assigns existing integration tests to suitable devices, operating system versions and screen sizes.",
          "Before launch, the preview shows available and missing combinations as well as the equipment requirements. Each matrix entry receives its own run ID.",
          "Web and Windows show results per combination. Missing mandatory devices and cancelled tests prevent a complete success status.",
        ],
      },
      {
        "phase": 78,
        "issue": 121,
        "title": "Test Flutter-Golden Tests with Visual Difference",
        "checks": [
          "Reference image, current image and difference are bound to widget, commit, renderer, fonts and resolution.",
          "Web and Windows provide synchronized magnification, a textual summary of the deviation and a comparison of affected image areas.",
          "New reference images require a reasoned individual confirmation. If the input is changed or if the reference is missing, the test remains open.",
        ],
      },
      {
        "phase": 79,
        "issue": 122,
        "title": "Systematic testing of accessibility and responsive layouts",
        "checks": [
          "Test profiles combine narrow and wide windows, high text scaling, bright and dark modes, and portrait and landscape format.",
          "Tests capture overflowing content, missing semantic labels, focus order and too small control areas with references.",
          "Web and Windows separate automated findings from manual screen reader exams. For a finding, a linked local map can be prepared.",
        ],
      },
      {
        "phase": 80,
        "issue": 123,
        "title": "Compare start time, image setup and memory consumption of Flutter apps",
        "checks": [
          "A defined scenario captures cold start, frame times and memory values in the appropriate build mode. Measurement method, device and sample size are stored.",
          "Comparisons only take into account suitable devices, scenarios and build modes. The warm-up phase, scatter and missing measurements are visible.",
          "Web and Windows show median, high percentiles and deviation from reference. Project-related limits are explained with the measured values.",
        ],
      },
      {
        "phase": 82,
        "issue": 125,
        "title": "Compare public Dart APIs between two versions",
        "checks": [
          "A version extract captures publicly exported types, constructors, methods, parameters and return types per library.",
          "Comparison distinguishes additions, removed symbols and potentially incompatible signature changes. Unclear cases require manual testing.",
          "Web and Windows link to base and head sites. The CLI creates a cleaned report with instructions on the choice of version.",
        ],
      },
      {
        "phase": 83,
        "issue": 126,
        "title": "Testing package changes against affected consumers",
        "checks": [
          "A preview identifies affected consumers, package commit, destination scores, temporary overrides and planned tests.",
          "The factory uses isolated working copies for reference and candidate runs. The original manifests and lock files remain unchanged.",
          "Web and Windows assign errors to the respective consumer and distinguish existing errors from newly occurring regressions.",
        ],
      },
      {
        "phase": 84,
        "issue": 127,
        "title": "Flutter and Dart SDK upgrades in a version matrix",
        "checks": [
          "Project profiles name reference SDK, candidate and supported minimum version. Missing installations are displayed before the run.",
          "Each SDK will run packet resolution, analysis, tests and agreed builds separately. Caches and lock files must not affect other runs.",
          "Web and Windows show the first deviant level, changed dependencies and incompatible projects. The CLI exports the Matrix.",
        ],
      },
      {
        "phase": 88,
        "issue": 131,
        "title": "Linking review notes to specific code changes",
        "checks": [
          "Local annotations reference repository, base and head SHA, file, diff page and row area.",
          "Web and Windows support answers, completion and reopening. Unclearly relatable comments are marked as obsolete on a new head.",
          "The release summary separates open mandatory findings from indications. A decision refers to the tested status and the associated threads.",
        ],
      },
      {
        "phase": 90,
        "issue": 133,
        "title": "Introduce personal inbox for queries and clearances",
        "checks": [
          "The inbox bundles assigned reviews, open queries and expiring exceptions with maturity, source and direct entry.",
          "Read, deferred and done are stored per account. Double events appear once. A new revision can reopen a completed operation.",
          "Web and Windows show the same entries and counters. When project access is withdrawn, content and references also disappear from local cache storage.",
        ],
      },
      {
        "phase": 91,
        "issue": 134,
        "title":
            "Set availability targets and error budgets for factory services",
        "checks": [
          "Per service, measurement window, target value, minimum data volume and handling of announced maintenance can be defined.",
          "Evaluation separates successful, failed and missing measurements. Remaining budget and calculation path are traceable for the selected period.",
          "Web and Windows show trends, current deviations and affected running IDs. The public status page contains only shared aggregated values.",
        ],
      },
      {
        "phase": 92,
        "issue": 135,
        "title": "Manage disruptions with time, actions and status messages",
        "checks": [
          "An incident includes affected components, severity, responsible, timestamps and the conditions investigation, cause detected, observation and corrected.",
          "Web and Windows Separate Internal Notes from a Public Report Draft. The status page only expressly shares texts.",
          "The degree generates a local follow-up with duration, impact and related follow-up. Multiple messages can be compiled in a traceable manner.",
        ],
      },
      {
        "phase": 93,
        "issue": 136,
        "title": "Control storage and record keeping",
        "checks": [
          "An inventory grouped file sets and sizes by project, type, age and purpose. Free memory and measurement time are visible.",
          "A preview lists candidates, expected space gain and protected files. Active runs, relapse copies and still referenced releases remain protected.",
          "Only admins are allowed to confirm an unchanged selection. Web and Windows Actually Log Removed and Skipped Files Separately.",
        ],
      },
      {
        "phase": 94,
        "issue": 137,
        "title": "Prepare complete profile restart with restart sample",
        "checks": [
          "A manifest captures board, order forms, settings, status history and selected evidence with scheme, size and checksum. The data omitted are named.",
          "An isolated import sample compares source and target stock and indicates newly assigned working copies, computers and registrations.",
          "Web and Windows show the test results. The CLI creates a relocation plan with return. The destination host starts with paused queue and invalid alt sessions.",
        ],
      },
      {
        "phase": 95,
        "issue": 138,
        "title":
            "Sampling of operational failures in an isolated test environment",
        "checks": [
          "Predefined local scenarios simulate an unreachable API, interrupted result transfer, limited memory and a stopped test computer.",
          "Each sample records expected behaviour, actual restart time, last checked status and remaining deviations.",
          "Web and Windows show comparison and follow-up measures. The CLI checks that no duplicate orders, lost cards or unexpected releases have arisen.",
        ],
      },
      {
        "phase": 96,
        "issue": 139,
        "title": "Adding new projects to the factory with a guided sample",
        "checks": [
          "The preview identifies from the selected checkout project type, package folder, SDK boundaries, test options and dependencies. Uncertain assignments require a choice.",
          "Web and Windows guide through responsibilities, testing environment and initial job simulation. A comparison shows all planned changes to the project profile.",
          "The CLI validates the proposed profile and an isolated reference run. Only after confirmation will the profile be taken over. A termination does not leave a partial registration.",
        ],
      },
      {
        "phase": 97,
        "issue": 140,
        "title": "Remove a full Flutter job on multiple target devices",
        "checks": [
          "For a shared Flutter app, a small UI job with testable criteria, device profiles and immutable output is selected.",
          "The run combines worker handovers, integration tests, image comparison, accessibility and performance with the same tested app commit.",
          "Web and Windows show deviations as well as the final human evaluation. Missing equipment or unexecuted tests remain explicitly open.",
        ],
      },
      {
        "phase": 98,
        "issue": 141,
        "title":
            "Acceptance a real package migration across multiple consumers",
        "checks": [
          "A separate package and at least two consumers actually affected are selected based on the dependency catalogue. Missing suitable consumers are documented as an obstacle.",
          "The pilot campaign links API difference, SDK matrix, migration tasks and independent reviews with the respective commits.",
          "Web and Windows show reference and candidate results per consumer. An intentionally outdated proof stops the subsequent step until a new check is available.",
        ],
      },
      {
        "phase": 99,
        "issue": 142,
        "title": "Test the operations manual and handover to a second operator",
        "checks": [
          "A versioned manual combines installation, rights granting, test computer, job, review, fault diagnosis, backup and restart with verifiable results.",
          "A second person performs the core processes in a fresh test profile. Assistance, time requirements, deviations and unclear steps are recorded.",
          "Web and Windows link from the affected views to the appropriate instructions. Open obstacles are given to responsible persons and follow-up steps.",
        ],
      },
      {
        "phase": 100,
        "issue": 143,
        "title": "Total phase acceptance 61–99 Documenting the next release decision",
        "checks": [
          "A matrix orders each phase of 61 until 99 the issue, the implementation status, the relevant evidence and still open restrictions. Missing or outdated evidence remains visible.",
          "CLI, Web and Windows compare the candidate with the starting point from phase 60 The test duration, stability, manual interventions and available cost values. Incomparable data are reported.",
          "The responsible person documents release or deferral with commit, justification, residual risks and return. The final report contains priority follow-up topics for the next roadmap.",
        ],
      },
    ],
  },
  "proof_references": {
    "title": "Acceptance · Reference projects 501–540",
    "cases": [
      {
        "phase": 501,
        "issue": 758,
        "title": "Prioritize gaps from 208–500 by risk",
        "checks": [
          "Prioritize gaps from 208–500 by risk · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 502,
        "issue": 759,
        "title": "Four project managers and test data set",
        "checks": [
          "Four project managers and test data set · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 503,
        "issue": 761,
        "title": "Fix an existing Flutter app on a commit",
        "checks": [
          "Fix an existing Flutter app on a commit · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 504,
        "issue": 763,
        "title": "Mirror a published Dart package locally",
        "checks": [
          "Mirror a published Dart package locally · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 505,
        "issue": 766,
        "title": "Choosing a monorepo with two consumers",
        "checks": [
          "Choosing a monorepo with two consumers · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 506,
        "issue": 768,
        "title": "Record a Windows app with offline mode",
        "checks": [
          "Record a Windows app with offline mode · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 507,
        "issue": 760,
        "title": "Capture SDK and host versions per project",
        "checks": [
          "Capture SDK and host versions per project · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 508,
        "issue": 762,
        "title": "Ensure measured values of the previous sequence",
        "checks": [
          "Ensure measured values of the previous sequence · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 509,
        "issue": 765,
        "title": "Start the same tests on a second host",
        "checks": [
          "Start the same tests on a second host · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 510,
        "issue": 764,
        "title": "Documenting deviations with responsible persons",
        "checks": [
          "Documenting deviations with responsible persons · Initial state and observed result",
          "Two different host abbreviations, identical source states and all deviations with jurisdiction.",
          "Four released projects can be reproduced on a second computer. Missing SDKs remain visible as blockers.",
        ],
      },
      {
        "phase": 511,
        "issue": 767,
        "title": "Setup assistant for empty profiles",
        "checks": [
          "Setup assistant for empty profiles · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 512,
        "issue": 769,
        "title": "Show host capabilities before signing up",
        "checks": [
          "Show host capabilities before signing up · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 513,
        "issue": 771,
        "title": "Explain SDK paths with version conflicts",
        "checks": [
          "Explain SDK paths with version conflicts · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 514,
        "issue": 773,
        "title": "Recognize project folders without write access",
        "checks": [
          "Recognize project folders without write access · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 515,
        "issue": 775,
        "title": "Bind project CLI to a verified path",
        "checks": [
          "Bind project CLI to a verified path · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 516,
        "issue": 777,
        "title": "Report missing package caches with size",
        "checks": [
          "Report missing package caches with size · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 517,
        "issue": 770,
        "title": "Create a test profile with example data",
        "checks": [
          "Create a test profile with example data · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 518,
        "issue": 772,
        "title": "Accompany the first order with help texts",
        "checks": [
          "Accompany the first order with help texts · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 519,
        "issue": 774,
        "title": "Continue interrupted establishment",
        "checks": [
          "Continue interrupted establishment · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 520,
        "issue": 776,
        "title": "Watch initial setup with fresh account",
        "checks": [
          "Watch initial setup with fresh account · Initial state and observed result",
          "With fresh account go to the first order. Then remove an SDK and check the indicated solution.",
          "A new person starts the first job on the web and Windows based on the interface and finds the cause of a missing installation.",
        ],
      },
      {
        "phase": 521,
        "issue": 778,
        "title": "Capture command capabilities per CLI version",
        "checks": [
          "Capture command capabilities per CLI version · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 522,
        "issue": 779,
        "title": "Agree on machine-readable output scheme",
        "checks": [
          "Agree on machine-readable output scheme · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 523,
        "issue": 780,
        "title": "Derive argument types from the command description",
        "checks": [
          "Derive argument types from the command description · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 524,
        "issue": 781,
        "title": "Show project and partial package before execution",
        "checks": [
          "Show project and partial package before execution · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 525,
        "issue": 782,
        "title": "Compare Dry-Run and Follow-Up",
        "checks": [
          "Compare Dry-Run and Follow-Up · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 526,
        "issue": 784,
        "title": "CLI events identified with order identifier",
        "checks": [
          "CLI events identified with order identifier · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 527,
        "issue": 786,
        "title": "Recovering progress after the change of session",
        "checks": [
          "Recovering progress after the change of session · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 528,
        "issue": 788,
        "title": "Passing on the break to the process tree",
        "checks": [
          "Passing on the break to the process tree · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 529,
        "issue": 791,
        "title": "Translating return codes into action instructions",
        "checks": [
          "Translating return codes into action instructions · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 530,
        "issue": 795,
        "title": "Joint contract tests for three surfaces",
        "checks": [
          "Joint contract tests for three surfaces · Initial state and observed result",
          "Compare version, arguments, order ID, exit code and behavior after termination on the three access routes.",
          "A CLI job delivers the same structured diagnosis in the terminal, browser and on Windows. An unknown order remains blocked.",
        ],
      },
      {
        "phase": 531,
        "issue": 783,
        "title": "Recognize FVM configurations",
        "checks": [
          "Recognize FVM configurations · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 532,
        "issue": 785,
        "title": "Read SDK specifications from pubspec",
        "checks": [
          "Read SDK specifications from pubspec · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 533,
        "issue": 787,
        "title": "Flutter revision with dart version pairing",
        "checks": [
          "Flutter revision with dart version pairing · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 534,
        "issue": 789,
        "title": "Group installed SDKs by origin",
        "checks": [
          "Group installed SDKs by origin · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 535,
        "issue": 792,
        "title": "Select Host Dependent Toolchains",
        "checks": [
          "Select Host Dependent Toolchains · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 536,
        "issue": 790,
        "title": "Design lock file for tool stands",
        "checks": [
          "Design lock file for tool stands · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 537,
        "issue": 794,
        "title": "Create a project local environment for each run",
        "checks": [
          "Create a project local environment for each run · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 538,
        "issue": 793,
        "title": "Preventing Cache Conflicts Between SDK Stands",
        "checks": [
          "Preventing Cache Conflicts Between SDK Stands · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 539,
        "issue": 796,
        "title": "Change samples at older age",
        "checks": [
          "Change samples at older age · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
      {
        "phase": 540,
        "issue": 797,
        "title": "Compare Parallel Builds on Separate SDKs",
        "checks": [
          "Compare Parallel Builds on Separate SDKs · Initial state and observed result",
          "Before and after the change back, check both Flutter revisions, dart versions, and separate cache directories.",
          "Two projects with different Flutter versions run in parallel without global SDK change.",
        ],
      },
    ],
  },
  "proof_projects": {
    "title": "Acceptance · Acquisition and generator 541–570",
    "cases": [
      {
        "phase": 541,
        "issue": 798,
        "title": "Offering first recording without writing",
        "checks": [
          "Offering first recording without writing · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 542,
        "issue": 799,
        "title": "Mark sub-projects and owners",
        "checks": [
          "Mark sub-projects and owners · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 543,
        "issue": 800,
        "title": "Exclude non-versioned files",
        "checks": [
          "Exclude non-versioned files · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 544,
        "issue": 801,
        "title": "Represent legacy folder structures",
        "checks": [
          "Represent legacy folder structures · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 545,
        "issue": 803,
        "title": "Deviating entry points",
        "checks": [
          "Deviating entry points · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 546,
        "issue": 805,
        "title": "Separate local configuration from source code",
        "checks": [
          "Separate local configuration from source code · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 547,
        "issue": 808,
        "title": "Submit Unknown Build Steps for Review",
        "checks": [
          "Submit Unknown Build Steps for Review · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 548,
        "issue": 812,
        "title": "Derive minimal analysis order",
        "checks": [
          "Derive minimal analysis order · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 549,
        "issue": 802,
        "title": "Export targeted correction as a patch",
        "checks": [
          "Export targeted correction as a patch · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 550,
        "issue": 804,
        "title": "Verify takeover by re-checkout",
        "checks": [
          "Verify takeover by re-checkout · Initial state and observed result",
          "Exclude unversioned files and compare inventories before and after a second checkout.",
          "A foreign example project remains byte-like after the initial test. The first proposed change is available as a separate diff.",
        ],
      },
      {
        "phase": 551,
        "issue": 807,
        "title": "Recording template origin in the project",
        "checks": [
          "Recording template origin in the project · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 552,
        "issue": 810,
        "title": "Read the version chain of the template",
        "checks": [
          "Read the version chain of the template · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 553,
        "issue": 806,
        "title": "Show local deviations to the base",
        "checks": [
          "Show local deviations to the base · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 554,
        "issue": 809,
        "title": "Differentiate between created and handwritten files",
        "checks": [
          "Differentiate between created and handwritten files · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 555,
        "issue": 811,
        "title": "Three-way comparison for updates",
        "checks": [
          "Three-way comparison for updates · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 556,
        "issue": 813,
        "title": "Assign renamed source files",
        "checks": [
          "Assign renamed source files · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 557,
        "issue": 814,
        "title": "Interactively decide conflicts per file",
        "checks": [
          "Interactively decide conflicts per file · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 558,
        "issue": 815,
        "title": "Applying Migration to Disposable Copy",
        "checks": [
          "Applying Migration to Disposable Copy · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 559,
        "issue": 816,
        "title": "Run Widget Tests Before and After Update",
        "checks": [
          "Run Widget Tests Before and After Update · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 560,
        "issue": 817,
        "title": "Return to the previous template version",
        "checks": [
          "Return to the previous template version · Initial state and observed result",
          "Demonstrate template version, colliding files, test results and local adjustment restoration.",
          "A Locally Adapted Notes App Gets a Template Correction. Changes to the same widget are declared as conflicts.",
        ],
      },
      {
        "phase": 561,
        "issue": 818,
        "title": "Transform technical terms into dart names",
        "checks": [
          "Transform technical terms into dart names · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 562,
        "issue": 819,
        "title": "Derive module paths from architectural profile",
        "checks": [
          "Derive module paths from architectural profile · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 563,
        "issue": 820,
        "title": "Create repository contract with result types",
        "checks": [
          "Create repository contract with result types · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 564,
        "issue": 821,
        "title": "Creating in-memory adapters with error paths",
        "checks": [
          "Creating in-memory adapters with error paths · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 565,
        "issue": 822,
        "title": "Create Riverpod Conditions for Charge and Error",
        "checks": [
          "Create Riverpod Conditions for Charge and Error · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 566,
        "issue": 823,
        "title": "GoRouter entry as a change",
        "checks": [
          "GoRouter entry as a change · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 567,
        "issue": 824,
        "title": "Reserve localization key",
        "checks": [
          "Reserve localization key · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 568,
        "issue": 825,
        "title": "Create a Widget Test with Overwritten Provider",
        "checks": [
          "Create a Widget Test with Overwritten Provider · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 569,
        "issue": 826,
        "title": "Report collisions before writing",
        "checks": [
          "Report collisions before writing · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
      {
        "phase": 570,
        "issue": 827,
        "title": "Check second generator run for empty diff",
        "checks": [
          "Check second generator run for empty diff · Initial state and observed result",
          "Checking both architectural profiles. Show the diff after the second run and react to an already edited file.",
          "A new feature can be created twice without overwriting existing classes or tests.",
        ],
      },
    ],
  },
  "proof_development": {
    "title": "Acceptance · Development 571–600",
    "cases": [
      {
        "phase": 571,
        "issue": 828,
        "title": "Variant model with mandatory fields",
        "checks": [
          "Variant model with mandatory fields · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 572,
        "issue": 829,
        "title": "Check environmental values without access data",
        "checks": [
          "Check environmental values without access data · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 573,
        "issue": 830,
        "title": "Reading Android Flavors",
        "checks": [
          "Reading Android Flavors · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 574,
        "issue": 831,
        "title": "Connect Apple schemes with variants",
        "checks": [
          "Connect Apple schemes with variants · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 575,
        "issue": 833,
        "title": "Setting Web Base Path per Deployment",
        "checks": [
          "Setting Web Base Path per Deployment · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 576,
        "issue": 835,
        "title": "Separate Windows product names and data paths",
        "checks": [
          "Separate Windows product names and data paths · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 577,
        "issue": 837,
        "title": "Invent variant-dependent icons",
        "checks": [
          "Invent variant-dependent icons · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 578,
        "issue": 839,
        "title": "Highlighting endpoint changes in review",
        "checks": [
          "Highlighting endpoint changes in review · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 579,
        "issue": 841,
        "title": "Stop Forbidden Combinations in Build",
        "checks": [
          "Stop Forbidden Combinations in Build · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 580,
        "issue": 832,
        "title": "Checking the parallel installation of two variants",
        "checks": [
          "Checking the parallel installation of two variants · Initial state and observed result",
          "Compare identifiers, endpoints, icons and access attempts with the demo profile.",
          "Demo and production show separate identifiers, endpoints and app icons. The demo build cannot read production data.",
        ],
      },
      {
        "phase": 581,
        "issue": 834,
        "title": "Observe file changes project-related",
        "checks": [
          "Observe file changes project-related · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 582,
        "issue": 836,
        "title": "Exclude generated expenses from the Watcher",
        "checks": [
          "Exclude generated expenses from the Watcher · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 583,
        "issue": 838,
        "title": "Combining rapid changes to a run",
        "checks": [
          "Combining rapid changes to a run · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 584,
        "issue": 840,
        "title": "Limit analysis to modified packages",
        "checks": [
          "Limit analysis to modified packages · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 585,
        "issue": 842,
        "title": "Extend test selection from Importgraph",
        "checks": [
          "Extend test selection from Importgraph · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 586,
        "issue": 843,
        "title": "Bind the result to the file status",
        "checks": [
          "Bind the result to the file status · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 587,
        "issue": 844,
        "title": "Detecting branch changes during the run",
        "checks": [
          "Detecting branch changes during the run · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 588,
        "issue": 845,
        "title": "Canceling obsolete tasks",
        "checks": [
          "Canceling obsolete tasks · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 589,
        "issue": 846,
        "title": "Open the last error from editor position",
        "checks": [
          "Open the last error from editor position · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 590,
        "issue": 847,
        "title": "Measure time until first feedback",
        "checks": [
          "Measure time until first feedback · Initial state and observed result",
          "Changed packages, tests achieved, file hash and the time of branch change.",
          "After a change, the factory re-runs affected tests and discards outdated results on a branch change.",
        ],
      },
      {
        "phase": 591,
        "issue": 848,
        "title": "Select a pilot order with observable benefits",
        "checks": [
          "Select a pilot order with observable benefits · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 592,
        "issue": 849,
        "title": "Repeat initial error as a test",
        "checks": [
          "Repeat initial error as a test · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 593,
        "issue": 850,
        "title": "Confirming the scope of changes with project team",
        "checks": [
          "Confirming the scope of changes with project team · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 594,
        "issue": 851,
        "title": "Feature isolated generate",
        "checks": [
          "Feature isolated generate · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 595,
        "issue": 852,
        "title": "Enable local adjustment of the patch",
        "checks": [
          "Enable local adjustment of the patch · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 596,
        "issue": 853,
        "title": "Check of two target platforms",
        "checks": [
          "Check of two target platforms · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 597,
        "issue": 854,
        "title": "Linking Order Report to Diff",
        "checks": [
          "Linking Order Report to Diff · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 598,
        "issue": 855,
        "title": "Capture independent feedback",
        "checks": [
          "Capture independent feedback · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 599,
        "issue": 856,
        "title": "Testing the withdrawal in fresh copy",
        "checks": [
          "Testing the withdrawal in fresh copy · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
      {
        "phase": 600,
        "issue": 857,
        "title": "Evaluate pilot costs and open blockers",
        "checks": [
          "Evaluate pilot costs and open blockers · Initial state and observed result",
          "Identify issue, patch checksum, regression test and return to baseline on web and Windows.",
          "A person can get from the issue to a reproducible patch on both surfaces and take it back completely.",
        ],
      },
    ],
  },
  "proof_architecture": {
    "title": "Acceptance · Architecture 601–700",
    "cases": [
      {
        "phase": 601,
        "issue": 859,
        "title": "Import Analyzer Results as Structured Data",
        "checks": [
          "Import Analyzer Results as Structured Data · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 602,
        "issue": 861,
        "title": "Source ranges on UTF-16-Represent positions",
        "checks": [
          "Source ranges on UTF-16-Represent positions · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 603,
        "issue": 863,
        "title": "Connecting Libraries and Part Files",
        "checks": [
          "Connecting Libraries and Part Files · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 604,
        "issue": 865,
        "title": "Dissolve conditional imports per platform",
        "checks": [
          "Dissolve conditional imports per platform · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 605,
        "issue": 858,
        "title": "Export lists with show and hide",
        "checks": [
          "Export lists with show and hide · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 606,
        "issue": 860,
        "title": "Connecting Obsolete APIs with Use Points",
        "checks": [
          "Connecting Obsolete APIs with Use Points · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 607,
        "issue": 862,
        "title": "Counting Generated Findings Separately",
        "checks": [
          "Counting Generated Findings Separately · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 608,
        "issue": 864,
        "title": "Compare diagnoses between commits",
        "checks": [
          "Compare diagnoses between commits · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 609,
        "issue": 866,
        "title": "Prioritize new warnings in the diff",
        "checks": [
          "Prioritize new warnings in the diff · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 610,
        "issue": 867,
        "title": "Compare line-based detection against analyzer",
        "checks": [
          "Compare line-based detection against analyzer · Initial state and observed result",
          "Match character positions including emoji and line breaks against the output of the dart analyzer.",
          "Alias imports and multiline declarations are resolved correctly in the test project. Non-analyzable files remain visible.",
        ],
      },
      {
        "phase": 611,
        "issue": 868,
        "title": "Derive modules from packet boundaries",
        "checks": [
          "Derive modules from packet boundaries · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 612,
        "issue": 869,
        "title": "Declare layers per feature",
        "checks": [
          "Declare layers per feature · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 613,
        "issue": 870,
        "title": "Graphically editing permitted access directions",
        "checks": [
          "Graphically editing permitted access directions · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 614,
        "issue": 872,
        "title": "Recognizing Transitive Bypasses",
        "checks": [
          "Recognizing Transitive Bypasses · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 615,
        "issue": 874,
        "title": "Group cycles by affected packets",
        "checks": [
          "Group cycles by affected packets · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 616,
        "issue": 876,
        "title": "Modeling platform-specific exceptions",
        "checks": [
          "Modeling platform-specific exceptions · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 617,
        "issue": 878,
        "title": "Exceptions provided with owner and expiration",
        "checks": [
          "Exceptions provided with owner and expiration · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 618,
        "issue": 881,
        "title": "Save existing violations as a baseline",
        "checks": [
          "Save existing violations as a baseline · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 619,
        "issue": 871,
        "title": "Representing Change of the Modular Graph",
        "checks": [
          "Representing Change of the Modular Graph · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 620,
        "issue": 873,
        "title": "Reproduction of rule checks in PR",
        "checks": [
          "Reproduction of rule checks in PR · Initial state and observed result",
          "Document prohibited transitive path, expiration date and reference to an approved exception.",
          "A new forbidden dependency is reported along with the path. A justified exception ends on the agreed date.",
        ],
      },
      {
        "phase": 621,
        "issue": 875,
        "title": "Visualize Provider Dependencies",
        "checks": [
          "Visualize Provider Dependencies · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 622,
        "issue": 877,
        "title": "Measure the lifetime of provider containers",
        "checks": [
          "Measure the lifetime of provider containers · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 623,
        "issue": 879,
        "title": "Control charge levels in the widget test",
        "checks": [
          "Control charge levels in the widget test · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 624,
        "issue": 880,
        "title": "Run time-dependent providers with test clock",
        "checks": [
          "Run time-dependent providers with test clock · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 625,
        "issue": 882,
        "title": "Delayed outdated responses",
        "checks": [
          "Delayed outdated responses · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 626,
        "issue": 883,
        "title": "Detecting the breakdown of the side change",
        "checks": [
          "Detecting the breakdown of the side change · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 627,
        "issue": 884,
        "title": "Testing disability after write access",
        "checks": [
          "Testing disability after write access · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 628,
        "issue": 885,
        "title": "Separate family parameters between accounts",
        "checks": [
          "Separate family parameters between accounts · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 629,
        "issue": 886,
        "title": "Check scope overrides for leaks",
        "checks": [
          "Check scope overrides for leaks · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 630,
        "issue": 887,
        "title": "Test restart with restored condition",
        "checks": [
          "Test restart with restored condition · Initial state and observed result",
          "Complete searches in reverse order and count the active listeners by dispose.",
          "For two overlapping searches, the younger result remains visible. After closing, no listener remains active.",
        ],
      },
      {
        "phase": 631,
        "issue": 888,
        "title": "Read route definitions from GoRouter",
        "checks": [
          "Read route definitions from GoRouter · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 632,
        "issue": 889,
        "title": "Linking Path Parameters to Types",
        "checks": [
          "Linking Path Parameters to Types · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 633,
        "issue": 890,
        "title": "Redirections as a graph",
        "checks": [
          "Redirections as a graph · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 634,
        "issue": 891,
        "title": "Recognizing Cyclical Guards",
        "checks": [
          "Recognizing Cyclical Guards · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 635,
        "issue": 892,
        "title": "Check login return with destination route",
        "checks": [
          "Check login return with destination route · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 636,
        "issue": 893,
        "title": "Deliver Deep Link at Cold Start",
        "checks": [
          "Deliver Deep Link at Cold Start · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 637,
        "issue": 894,
        "title": "Testing back navigation via nested tabs",
        "checks": [
          "Testing back navigation via nested tabs · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 638,
        "issue": 895,
        "title": "Check browser reload on subroute",
        "checks": [
          "Check browser reload on subroute · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 639,
        "issue": 896,
        "title": "Try Desktop Link with Second Instance",
        "checks": [
          "Try Desktop Link with Second Instance · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 640,
        "issue": 897,
        "title": "Delete private history when logging out",
        "checks": [
          "Delete private history when logging out · Initial state and observed result",
          "Check protected deep link before registration and after logging-off including return.",
          "A protected detail page can be opened via a valid link. After logging off, the private history remains blocked.",
        ],
      },
      {
        "phase": 641,
        "issue": 898,
        "title": "Catalog layout boundaries per page",
        "checks": [
          "Catalog layout boundaries per page · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 642,
        "issue": 899,
        "title": "Small Smartphone View render",
        "checks": [
          "Small Smartphone View render · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 643,
        "issue": 900,
        "title": "Simulate foldable displays with separation area",
        "checks": [
          "Simulate foldable displays with separation area · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 644,
        "issue": 902,
        "title": "Check the tablet in the split window",
        "checks": [
          "Check the tablet in the split window · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 645,
        "issue": 904,
        "title": "Acceptance Desktop Windows Insteplessly",
        "checks": [
          "Acceptance Desktop Windows Insteplessly · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 646,
        "issue": 906,
        "title": "Combining text scaling with minimum widths",
        "checks": [
          "Combining text scaling with minimum widths · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 647,
        "issue": 908,
        "title": "Get focus on changing layout",
        "checks": [
          "Get focus on changing layout · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 648,
        "issue": 901,
        "title": "Maintain inputs during rotation",
        "checks": [
          "Maintain inputs during rotation · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 649,
        "issue": 903,
        "title": "Check scroll position after size change",
        "checks": [
          "Check scroll position after size change · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 650,
        "issue": 905,
        "title": "Report overflow with widget path",
        "checks": [
          "Report overflow with widget path · Initial state and observed result",
          "Measure input, focus, scroll position and overflows during rotation and changed column number.",
          "A form retains focus and input during size changes, screen rotation, and switching between single- and two-column views.",
        ],
      },
      {
        "phase": 651,
        "issue": 907,
        "title": "Separating brand colors and semantic roles",
        "checks": [
          "Separating brand colors and semantic roles · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 652,
        "issue": 909,
        "title": "Capture typography scale and font weights",
        "checks": [
          "Capture typography scale and font weights · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 653,
        "issue": 910,
        "title": "Versioning Distances and Radii",
        "checks": [
          "Versioning Distances and Radii · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 654,
        "issue": 911,
        "title": "Flutter ThemeExtension ableiten",
        "checks": [
          "Flutter ThemeExtension ableiten · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 655,
        "issue": 912,
        "title": "Generate CSS variables for tailwind",
        "checks": [
          "Generate CSS variables for tailwind · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 656,
        "issue": 913,
        "title": "Document status of buttons and inputs",
        "checks": [
          "Document status of buttons and inputs · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 657,
        "issue": 914,
        "title": "Compare dark and bright scheme",
        "checks": [
          "Compare dark and bright scheme · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 658,
        "issue": 915,
        "title": "Checking contrasts before taking over",
        "checks": [
          "Checking contrasts before taking over · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 659,
        "issue": 916,
        "title": "Tracking Token Changes to the Widget",
        "checks": [
          "Tracking Token Changes to the Widget · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 660,
        "issue": 917,
        "title": "Remove component gallery on web and Windows",
        "checks": [
          "Remove component gallery on web and Windows · Initial state and observed result",
          "Compare the changed token on both platforms and name affected states.",
          "A changed color value reaches React and Flutter via the same source. The comparison shows exactly the affected conditions.",
        ],
      },
      {
        "phase": 661,
        "issue": 918,
        "title": "Export Semantic Tree by Route",
        "checks": [
          "Export Semantic Tree by Route · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 662,
        "issue": 919,
        "title": "Localize duplicate action names",
        "checks": [
          "Localize duplicate action names · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 663,
        "issue": 920,
        "title": "Compare Tab sequence with target sequence",
        "checks": [
          "Compare Tab sequence with target sequence · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 664,
        "issue": 921,
        "title": "Focus in dialogues and check after closure",
        "checks": [
          "Focus in dialogues and check after closure · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 665,
        "issue": 922,
        "title": "Reading errors",
        "checks": [
          "Reading errors · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 666,
        "issue": 923,
        "title": "Testing reduced movement to system specifications",
        "checks": [
          "Testing reduced movement to system specifications · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 667,
        "issue": 924,
        "title": "Logging with TalkBack",
        "checks": [
          "Logging with TalkBack · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 668,
        "issue": 925,
        "title": "VoiceOver rotor am iPhone check",
        "checks": [
          "VoiceOver rotor am iPhone check · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 669,
        "issue": 926,
        "title": "Test Windows Voice Output with Keyboard",
        "checks": [
          "Test Windows Voice Output with Keyboard · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 670,
        "issue": 927,
        "title": "Re-engagement of core travel independently",
        "checks": [
          "Re-engagement of core travel independently · Initial state and observed result",
          "Log keyboard sequence and screen reader result of an independent person.",
          "A second person does the core task by keyboard and screen reader. Blocking findings receive reproducible steps.",
        ],
      },
      {
        "phase": 671,
        "issue": 928,
        "title": "Determine translation sources per package",
        "checks": [
          "Determine translation sources per package · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 672,
        "issue": 929,
        "title": "Typing ICU placeholders",
        "checks": [
          "Typing ICU placeholders · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 673,
        "issue": 931,
        "title": "Testing plural forms with boundary values",
        "checks": [
          "Testing plural forms with boundary values · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 674,
        "issue": 933,
        "title": "Check the date change between time zones",
        "checks": [
          "Check the date change between time zones · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 675,
        "issue": 935,
        "title": "Separate Currency Rounding from Presentation",
        "checks": [
          "Separate Currency Rounding from Presentation · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 676,
        "issue": 937,
        "title": "Testing right-to-left navigation",
        "checks": [
          "Testing right-to-left navigation · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 677,
        "issue": 930,
        "title": "Checking mixed numbers and texts",
        "checks": [
          "Checking mixed numbers and texts · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 678,
        "issue": 932,
        "title": "Taking Long Pseudotexts as Golden",
        "checks": [
          "Taking Long Pseudotexts as Golden · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 679,
        "issue": 934,
        "title": "Report missing translations before publication",
        "checks": [
          "Report missing translations before publication · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 680,
        "issue": 936,
        "title": "Change of language without data loss",
        "checks": [
          "Change of language without data loss · Initial state and observed result",
          "Check amounts in smallest currency unit and the text direction in three languages.",
          "German, English and an Arabic RTL view go through the same order with correct values and intact layout.",
        ],
      },
      {
        "phase": 681,
        "issue": 938,
        "title": "Take reference database from the app",
        "checks": [
          "Take reference database from the app · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 682,
        "issue": 939,
        "title": "Testing migration chain on old profiles",
        "checks": [
          "Testing migration chain on old profiles · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 683,
        "issue": 940,
        "title": "Permanently store local queues",
        "checks": [
          "Permanently store local queues · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 684,
        "issue": 941,
        "title": "Marking write processes idempotent",
        "checks": [
          "Marking write processes idempotent · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 685,
        "issue": 942,
        "title": "Reconcile Deleted Records Between Clients",
        "checks": [
          "Reconcile Deleted Records Between Clients · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 686,
        "issue": 943,
        "title": "Offer conflict view with both versions",
        "checks": [
          "Offer conflict view with both versions · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 687,
        "issue": 944,
        "title": "Log field-by-field merging",
        "checks": [
          "Log field-by-field merging · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 688,
        "issue": 945,
        "title": "Blocking account changes with open changes",
        "checks": [
          "Blocking account changes with open changes · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 689,
        "issue": 946,
        "title": "Provoke cancellation before server receipt",
        "checks": [
          "Provoke cancellation before server receipt · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 690,
        "issue": 947,
        "title": "Verify conflict decision after restart",
        "checks": [
          "Verify conflict decision after restart · Initial state and observed result",
          "Compare both offline versions and the saved result after restart.",
          "Two real Flutter clients change the same dataset offline. The chosen conflict resolution is maintained after a restart.",
        ],
      },
      {
        "phase": 691,
        "issue": 948,
        "title": "Version OpenAPI contracts per environment",
        "checks": [
          "Version OpenAPI contracts per environment · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 692,
        "issue": 949,
        "title": "Resolve local schema references recursively",
        "checks": [
          "Resolve local schema references recursively · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 693,
        "issue": 950,
        "title": "Compare Optionality and Zero Values",
        "checks": [
          "Compare Optionality and Zero Values · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 694,
        "issue": 951,
        "title": "Linking Removed Enum Values to Users",
        "checks": [
          "Linking Removed Enum Values to Users · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 695,
        "issue": 952,
        "title": "Create a Dart Client with Fixed Version",
        "checks": [
          "Create a Dart Client with Fixed Version · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 696,
        "issue": 953,
        "title": "Create compatibility fixtures for two versions",
        "checks": [
          "Create compatibility fixtures for two versions · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 697,
        "issue": 954,
        "title": "Testing Pagination with Parallel Changes",
        "checks": [
          "Testing Pagination with Parallel Changes · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 698,
        "issue": 955,
        "title": "Check repetition after time-out",
        "checks": [
          "Check repetition after time-out · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 699,
        "issue": 956,
        "title": "Make error responses visible in the widget",
        "checks": [
          "Make error responses visible in the widget · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
      {
        "phase": 700,
        "issue": 957,
        "title": "Change of contract with relapse version sample",
        "checks": [
          "Change of contract with relapse version sample · Initial state and observed result",
          "Link remote enum values to dependent clients and record the fallback test.",
          "An Incompatible Contract Update Fails Before the Merge. After adjustment, old and new clients run against the test server.",
        ],
      },
    ],
  },
  "proof_quality": {
    "title": "Acceptance · Quality 701–800",
    "cases": [
      {
        "phase": 701,
        "issue": 958,
        "title": "Read test identifiers from real runs",
        "checks": [
          "Read test identifiers from real runs · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 702,
        "issue": 959,
        "title": "Normalize Coverage with Source Paths",
        "checks": [
          "Normalize Coverage with Source Paths · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 703,
        "issue": 960,
        "title": "Update test dependencies per commit",
        "checks": [
          "Update test dependencies per commit · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 704,
        "issue": 961,
        "title": "Recognize altered public symbols",
        "checks": [
          "Recognize altered public symbols · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 705,
        "issue": 962,
        "title": "Identify affected consumers recursively",
        "checks": [
          "Identify affected consumers recursively · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 706,
        "issue": 963,
        "title": "Mark Dynamic Calls as Unsafe",
        "checks": [
          "Mark Dynamic Calls as Unsafe · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 707,
        "issue": 964,
        "title": "Complete Run for Force Critical Paths",
        "checks": [
          "Complete Run for Force Critical Paths · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 708,
        "issue": 965,
        "title": "Measure selection against full suite",
        "checks": [
          "Measure selection against full suite · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 709,
        "issue": 966,
        "title": "Reduction of missed errors to selection rule",
        "checks": [
          "Reduction of missed errors to selection rule · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 710,
        "issue": 967,
        "title": "Calibrate thresholds per project",
        "checks": [
          "Calibrate thresholds per project · Initial state and observed result",
          "Measure comparison run and shortened run. If there is a hidden error, re-run the full suite.",
          "A small change saves test time. A deliberately hidden error forces the wider suite and remains visible.",
        ],
      },
      {
        "phase": 711,
        "issue": 968,
        "title": "Record test order and seed",
        "checks": [
          "Record test order and seed · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 712,
        "issue": 969,
        "title": "Repeat with identical inputs",
        "checks": [
          "Repeat with identical inputs · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 713,
        "issue": 970,
        "title": "Order systematic variation",
        "checks": [
          "Order systematic variation · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 714,
        "issue": 971,
        "title": "Identify shared file accesses",
        "checks": [
          "Identify shared file accesses · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 715,
        "issue": 972,
        "title": "Log Unsolved timers and streams",
        "checks": [
          "Log Unsolved timers and streams · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 716,
        "issue": 973,
        "title": "Grouping timeouts by host",
        "checks": [
          "Grouping timeouts by host · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 717,
        "issue": 974,
        "title": "Distinguishing Infrastructure Errors from Assertion Errors",
        "checks": [
          "Distinguishing Infrastructure Errors from Assertion Errors · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 718,
        "issue": 975,
        "title": "Represent instability with sample size",
        "checks": [
          "Represent instability with sample size · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 719,
        "issue": 976,
        "title": "Manage quarantine with expiration date",
        "checks": [
          "Manage quarantine with expiration date · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 720,
        "issue": 977,
        "title": "Confirm repair over multiple runs",
        "checks": [
          "Confirm repair over multiple runs · Initial state and observed result",
          "Failed attempts and subsequent uninterrupted success series with cause.",
          "A sporadic test is repeated, gets a cause and can only be removed from observation after stable runs.",
        ],
      },
      {
        "phase": 721,
        "issue": 978,
        "title": "Record reference profile with fonts and renderers",
        "checks": [
          "Record reference profile with fonts and renderers · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 722,
        "issue": 979,
        "title": "Trigger widget recordings after a stable frame",
        "checks": [
          "Trigger widget recordings after a stable frame · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 723,
        "issue": 980,
        "title": "Put animated content on a fixed time",
        "checks": [
          "Put animated content on a fixed time · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 724,
        "issue": 981,
        "title": "Delimit masks with justification and area",
        "checks": [
          "Delimit masks with justification and area · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 725,
        "issue": 982,
        "title": "Spatially grouping pixel deviations",
        "checks": [
          "Spatially grouping pixel deviations · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 726,
        "issue": 984,
        "title": "Detect layout shifts separately",
        "checks": [
          "Detect layout shifts separately · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 727,
        "issue": 983,
        "title": "Before and after synchronously zooming",
        "checks": [
          "Before and after synchronously zooming · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 728,
        "issue": 985,
        "title": "Create reference changes as your own patch",
        "checks": [
          "Create reference changes as your own patch · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 729,
        "issue": 986,
        "title": "Capture consent of a second person",
        "checks": [
          "Capture consent of a second person · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 730,
        "issue": 987,
        "title": "Repeat reference status on new runner",
        "checks": [
          "Repeat reference status on new runner · Initial state and observed result",
          "Compare limits of image difference with the target widget and write privileges for the template.",
          "An intentionally shifted button creates a localized image difference. An unauthorized change of reference remains blocked.",
        ],
      },
      {
        "phase": 731,
        "issue": 988,
        "title": "Prepare Profilebuild for Measurements",
        "checks": [
          "Prepare Profilebuild for Measurements · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 732,
        "issue": 989,
        "title": "Separately capture cold start and hot start",
        "checks": [
          "Separately capture cold start and hot start · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 733,
        "issue": 990,
        "title": "Measure time until first interaction",
        "checks": [
          "Measure time until first interaction · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 734,
        "issue": 991,
        "title": "Import frame times of a scroll route",
        "checks": [
          "Import frame times of a scroll route · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 735,
        "issue": 992,
        "title": "Separating grid and UI work",
        "checks": [
          "Separating grid and UI work · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 736,
        "issue": 993,
        "title": "Compare memory after ten navigations",
        "checks": [
          "Compare memory after ten navigations · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 737,
        "issue": 994,
        "title": "Watch image cache under load",
        "checks": [
          "Watch image cache under load · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 738,
        "issue": 995,
        "title": "Calculate the variation of several measurement series",
        "checks": [
          "Calculate the variation of several measurement series · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 739,
        "issue": 996,
        "title": "Limiting Budget Violations on Commit",
        "checks": [
          "Limiting Budget Violations on Commit · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 740,
        "issue": 997,
        "title": "Repeat correction on the same device",
        "checks": [
          "Repeat correction on the same device · Initial state and observed result",
          "Record the measuring device, measurement profile and p95 before and after the correction to the budget.",
          "An installed deceleration is detected under the same measuring conditions. After the correction, the app reaches its budget again.",
        ],
      },
      {
        "phase": 741,
        "issue": 998,
        "title": "Register ADB devices with test release",
        "checks": [
          "Register ADB devices with test release · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 742,
        "issue": 999,
        "title": "Compare API Level and ABI with Order",
        "checks": [
          "Compare API Level and ABI with Order · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 743,
        "issue": 1000,
        "title": "Reserve test device for time windows",
        "checks": [
          "Reserve test device for time windows · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 744,
        "issue": 1001,
        "title": "Starting the emulator from a known snapshot",
        "checks": [
          "Starting the emulator from a known snapshot · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 745,
        "issue": 1002,
        "title": "Check APK identity before installation",
        "checks": [
          "Check APK identity before installation · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 746,
        "issue": 1003,
        "title": "Perform initial installation with synthetic accounts",
        "checks": [
          "Perform initial installation with synthetic accounts · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 747,
        "issue": 1004,
        "title": "Executing an update on existing data",
        "checks": [
          "Executing an update on existing data · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 748,
        "issue": 1005,
        "title": "Provoke withdrawal of authorization and end of the process",
        "checks": [
          "Provoke withdrawal of authorization and end of the process · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 749,
        "issue": 1006,
        "title": "Exporting diagnoses without device identifier",
        "checks": [
          "Exporting diagnoses without device identifier · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 750,
        "issue": 1007,
        "title": "Re-release device after cleaning",
        "checks": [
          "Re-release device after cleaning · Initial state and observed result",
          "Match reservation time, data checksums and re-checking of devices after runner failure.",
          "An update on a reserved Android test device preserves sample data. After a runner failure, the device is checked again.",
        ],
      },
      {
        "phase": 751,
        "issue": 1008,
        "title": "Check Xcode Selection and Runtime",
        "checks": [
          "Check Xcode Selection and Runtime · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 752,
        "issue": 1009,
        "title": "Validate Xcode Project and Scheme",
        "checks": [
          "Validate Xcode Project and Scheme · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 753,
        "issue": 1010,
        "title": "Resolve Swift Packages and Pods from Lock Files",
        "checks": [
          "Resolve Swift Packages and Pods from Lock Files · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 754,
        "issue": 1011,
        "title": "Create a simulator with its own identifier",
        "checks": [
          "Create a simulator with its own identifier · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 755,
        "issue": 1012,
        "title": "Set language and region specifications",
        "checks": [
          "Set language and region specifications · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 756,
        "issue": 1013,
        "title": "Test bundle on iPhone and iPad Execution",
        "checks": [
          "Test bundle on iPhone and iPad Execution · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 757,
        "issue": 1014,
        "title": "Reset permission dialog in the simulator",
        "checks": [
          "Reset permission dialog in the simulator · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 758,
        "issue": 1015,
        "title": "Start instrument sample with existing test profile",
        "checks": [
          "Start instrument sample with existing test profile · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 759,
        "issue": 1016,
        "title": "Connect XCResult findings with widget testing",
        "checks": [
          "Connect XCResult findings with widget testing · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 760,
        "issue": 1017,
        "title": "Cleaning up temporary equipment after termination",
        "checks": [
          "Cleaning up temporary equipment after termination · Initial state and observed result",
          "Name simulator sizes, device release and remaining temporary simulators.",
          "An app runs on two simulator sizes and an approved device. A broken run does not leave a temporary simulator.",
        ],
      },
      {
        "phase": 761,
        "issue": 1018,
        "title": "Build JavaScript and Wasm output",
        "checks": [
          "Build JavaScript and Wasm output · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 762,
        "issue": 1019,
        "title": "Map subpath with local web server",
        "checks": [
          "Map subpath with local web server · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 763,
        "issue": 1020,
        "title": "Managing browser profiles separately",
        "checks": [
          "Managing browser profiles separately · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 764,
        "issue": 1021,
        "title": "First visit without cache measurement",
        "checks": [
          "First visit without cache measurement · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 765,
        "issue": 1022,
        "title": "Reload dynamic route entry",
        "checks": [
          "Reload dynamic route entry · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 766,
        "issue": 1023,
        "title": "Simulate network loss during form shipping",
        "checks": [
          "Simulate network loss during form shipping · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 767,
        "issue": 1024,
        "title": "Provide second version in the same profile",
        "checks": [
          "Provide second version in the same profile · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 768,
        "issue": 1025,
        "title": "Recognize obsolete assets by checksum",
        "checks": [
          "Recognize obsolete assets by checksum · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 769,
        "issue": 1026,
        "title": "Compare keyboard flow in three engines",
        "checks": [
          "Compare keyboard flow in three engines · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 770,
        "issue": 1027,
        "title": "Switch to the last consistent version",
        "checks": [
          "Switch to the last consistent version · Initial state and observed result",
          "Check subpath and loaded asset versions of an existing browser session.",
          "An existing session is updated to a new status under a subpath. No browser loads outdated assets.",
        ],
      },
      {
        "phase": 771,
        "issue": 1028,
        "title": "Selecting a clean VM image",
        "checks": [
          "Selecting a clean VM image · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 772,
        "issue": 1029,
        "title": "Checking architecture and runtime dependencies",
        "checks": [
          "Checking architecture and runtime dependencies · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 773,
        "issue": 1030,
        "title": "Launch Portable Package Without Admin Rights",
        "checks": [
          "Launch Portable Package Without Admin Rights · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 774,
        "issue": 1031,
        "title": "Run installers with test profile",
        "checks": [
          "Run installers with test profile · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 775,
        "issue": 1032,
        "title": "Compare Desktop Engine and React View",
        "checks": [
          "Compare Desktop Engine and React View · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 776,
        "issue": 1033,
        "title": "Check window position when changing monitors",
        "checks": [
          "Check window position when changing monitors · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 777,
        "issue": 1034,
        "title": "Move the update when the order is running",
        "checks": [
          "Move the update when the order is running · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 778,
        "issue": 1035,
        "title": "Rolling back incorrect installation",
        "checks": [
          "Rolling back incorrect installation · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 779,
        "issue": 1036,
        "title": "Test uninstallation with explicit profile selection",
        "checks": [
          "Test uninstallation with explicit profile selection · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 780,
        "issue": 1037,
        "title": "Verify reinstall from backup",
        "checks": [
          "Verify reinstall from backup · Initial state and observed result",
          "Check installation order and recovery of the optionally secured Windows profile.",
          "A fresh Windows VM installs, updates and removes the factory. An optional secured user profile remains recoverable.",
        ],
      },
      {
        "phase": 781,
        "issue": 1038,
        "title": "Check Linux bundles on libraries",
        "checks": [
          "Check Linux bundles on libraries · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 782,
        "issue": 1039,
        "title": "Test desktop entry against start path",
        "checks": [
          "Test desktop entry against start path · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 783,
        "issue": 1040,
        "title": "Compare Wayland and X11 profiles",
        "checks": [
          "Compare Wayland and X11 profiles · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 784,
        "issue": 1042,
        "title": "Serving file dialog via portal",
        "checks": [
          "Serving file dialog via portal · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 785,
        "issue": 1041,
        "title": "macOS-Reading sandbox rights",
        "checks": [
          "macOS-Reading sandbox rights · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 786,
        "issue": 1043,
        "title": "Reopen shared folders",
        "checks": [
          "Reopen shared folders · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 787,
        "issue": 1044,
        "title": "Check multi-window focus and menu shortcuts",
        "checks": [
          "Check multi-window focus and menu shortcuts · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 788,
        "issue": 1045,
        "title": "Test drag-and-drop with Unicode paths",
        "checks": [
          "Test drag-and-drop with Unicode paths · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 789,
        "issue": 1046,
        "title": "Sleep mode during writing rehearsal",
        "checks": [
          "Sleep mode during writing rehearsal · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 790,
        "issue": 1047,
        "title": "Acceptance Desktop Behavior in Comparison Table",
        "checks": [
          "Acceptance Desktop Behavior in Comparison Table · Initial state and observed result",
          "file content before and after cancellation in Linux and macOS abgleichen.",
          "On both desktops, two people open and save the same file and can cancel the dialog without side effects.",
        ],
      },
      {
        "phase": 791,
        "issue": 1048,
        "title": "Defining Journey Together as Steps",
        "checks": [
          "Defining Journey Together as Steps · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 792,
        "issue": 1049,
        "title": "Isolate test account per destination",
        "checks": [
          "Isolate test account per destination · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 793,
        "issue": 1050,
        "title": "Fixing the local API status",
        "checks": [
          "Fixing the local API status · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 794,
        "issue": 1051,
        "title": "Assign smartphone and desktop actions",
        "checks": [
          "Assign smartphone and desktop actions · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 795,
        "issue": 1052,
        "title": "Distribute execution via runners",
        "checks": [
          "Distribute execution via runners · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 796,
        "issue": 1053,
        "title": "Intermediate results after step comparison",
        "checks": [
          "Intermediate results after step comparison · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 797,
        "issue": 1054,
        "title": "Marking lack of platform capabilities",
        "checks": [
          "Marking lack of platform capabilities · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 798,
        "issue": 1055,
        "title": "Isolate first deviant step",
        "checks": [
          "Isolate first deviant step · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 799,
        "issue": 1056,
        "title": "Repeat failed target sample",
        "checks": [
          "Repeat failed target sample · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
      {
        "phase": 800,
        "issue": 1057,
        "title": "Confirming comparison by an independent person",
        "checks": [
          "Confirming comparison by an independent person · Initial state and observed result",
          "Compare mandatory platforms, data status and results of the same user journey.",
          "A user journey runs with identical data set on all agreed platforms. Any missing platform remains explicitly open.",
        ],
      },
    ],
  },
  "proof_delivery": {
    "title": "Acceptance · Supply chain 801–900",
    "cases": [
      {
        "phase": 801,
        "issue": 1058,
        "title": "Connecting success criteria with user travel",
        "checks": [
          "Connecting success criteria with user travel · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 802,
        "issue": 1059,
        "title": "Assigning existing requirements from issues",
        "checks": [
          "Assigning existing requirements from issues · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 803,
        "issue": 1060,
        "title": "Show contradictions between examples",
        "checks": [
          "Show contradictions between examples · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 804,
        "issue": 1061,
        "title": "Collecting Missing Assumptions as Questions",
        "checks": [
          "Collecting Missing Assumptions as Questions · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 805,
        "issue": 1062,
        "title": "Evaluate alternatives by effort and return",
        "checks": [
          "Evaluate alternatives by effort and return · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 806,
        "issue": 1063,
        "title": "Divide changes into demonstrable steps",
        "checks": [
          "Divide changes into demonstrable steps · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 807,
        "issue": 1064,
        "title": "Set a negative test per step",
        "checks": [
          "Set a negative test per step · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 808,
        "issue": 1065,
        "title": "Make changes known after release",
        "checks": [
          "Make changes known after release · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 809,
        "issue": 1066,
        "title": "Targeted renewing of affected decisions",
        "checks": [
          "Targeted renewing of affected decisions · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 810,
        "issue": 1067,
        "title": "Demonstrate result against original target",
        "checks": [
          "Demonstrate result against original target · Initial state and observed result",
          "Confirmed order scope, steps executed and stopping point in case of ambiguity.",
          "An unclear order is stopped before execution. After clarification, only the confirmed scope is implemented.",
        ],
      },
      {
        "phase": 811,
        "issue": 1068,
        "title": "Define roles for planning and implementation",
        "checks": [
          "Define roles for planning and implementation · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 812,
        "issue": 1069,
        "title": "Limiting permissible project paths per role",
        "checks": [
          "Limiting permissible project paths per role · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 813,
        "issue": 1070,
        "title": "Introducing levels of trust in contextual sources",
        "checks": [
          "Introducing levels of trust in contextual sources · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 814,
        "issue": 1071,
        "title": "Marking unchecked documents as data",
        "checks": [
          "Marking unchecked documents as data · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 815,
        "issue": 1072,
        "title": "Select Source Context by Change Target",
        "checks": [
          "Select Source Context by Change Target · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 816,
        "issue": 1073,
        "title": "Show tool calls before execution",
        "checks": [
          "Show tool calls before execution · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 817,
        "issue": 1074,
        "title": "Reject access outside the scope",
        "checks": [
          "Reject access outside the scope · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 818,
        "issue": 1075,
        "title": "Limiting effort and duration per contract",
        "checks": [
          "Limiting effort and duration per contract · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 819,
        "issue": 1076,
        "title": "Connecting inquiries with intermediate status",
        "checks": [
          "Connecting inquiries with intermediate status · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 820,
        "issue": 1077,
        "title": "Carry out roll changes with test report",
        "checks": [
          "Carry out roll changes with test report · Initial state and observed result",
          "Requested permissions against the shared tool set and actual use match.",
          "A test order separates data and instructions. An additional statement from an issue does not extend tool rights.",
        ],
      },
      {
        "phase": 821,
        "issue": 1078,
        "title": "Runner skills when signing up",
        "checks": [
          "Runner skills when signing up · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 822,
        "issue": 1079,
        "title": "Pin container images by digest",
        "checks": [
          "Pin container images by digest · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 823,
        "issue": 1080,
        "title": "Embedding project files read-only",
        "checks": [
          "Embedding project files read-only · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 824,
        "issue": 1082,
        "title": "Provide separate output folders",
        "checks": [
          "Provide separate output folders · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 825,
        "issue": 1081,
        "title": "Check Temporary Accounts for Windows Jobs",
        "checks": [
          "Check Temporary Accounts for Windows Jobs · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 826,
        "issue": 1085,
        "title": "Explicitly allow outgoing network goals",
        "checks": [
          "Explicitly allow outgoing network goals · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 827,
        "issue": 1084,
        "title": "Link the process tree to the run ID",
        "checks": [
          "Link the process tree to the run ID · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 828,
        "issue": 1083,
        "title": "Limit CPU and memory",
        "checks": [
          "Limit CPU and memory · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 829,
        "issue": 1086,
        "title": "Test abort with orphaned child process",
        "checks": [
          "Test abort with orphaned child process · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 830,
        "issue": 1087,
        "title": "Detecting Resource Release after Failure",
        "checks": [
          "Detecting Resource Release after Failure · Initial state and observed result",
          "Time limit, remaining child processes and denied file accesses document.",
          "A test run with an exceeded time limit ends together with child processes. Personal files and external projects remain inaccessible.",
        ],
      },
      {
        "phase": 831,
        "issue": 1088,
        "title": "Recording order statuses permanently",
        "checks": [
          "Recording order statuses permanently · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 832,
        "issue": 1089,
        "title": "Matching requirements with runner profiles",
        "checks": [
          "Matching requirements with runner profiles · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 833,
        "issue": 1090,
        "title": "Planning fair order between projects",
        "checks": [
          "Planning fair order between projects · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 834,
        "issue": 1091,
        "title": "Temporary reservations",
        "checks": [
          "Temporary reservations · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 835,
        "issue": 1092,
        "title": "Separating progress and signs of life",
        "checks": [
          "Separating progress and signs of life · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 836,
        "issue": 1093,
        "title": "Recognizing orphaned reservations",
        "checks": [
          "Recognizing orphaned reservations · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 837,
        "issue": 1094,
        "title": "Labeling new attempt with generation",
        "checks": [
          "Labeling new attempt with generation · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 838,
        "issue": 1095,
        "title": "Keep late results in quarantine",
        "checks": [
          "Keep late results in quarantine · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 839,
        "issue": 1097,
        "title": "Receipt and artifact jointly recorded",
        "checks": [
          "Receipt and artifact jointly recorded · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 840,
        "issue": 1096,
        "title": "Failure to adjust during transfer of results",
        "checks": [
          "Failure to adjust during transfer of results · Initial state and observed result",
          "Compare generation and run identifier of discarded results with the valid test.",
          "A job survives a computer failure. Delayed results cannot replace current attempt.",
        ],
      },
      {
        "phase": 841,
        "issue": 1098,
        "title": "Pre-mark planned file areas",
        "checks": [
          "Pre-mark planned file areas · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 842,
        "issue": 1099,
        "title": "Couple changes with a common API",
        "checks": [
          "Couple changes with a common API · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 843,
        "issue": 1100,
        "title": "Create separate working copies per candidate",
        "checks": [
          "Create separate working copies per candidate · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 844,
        "issue": 1101,
        "title": "Distribute tasks by dependencies",
        "checks": [
          "Distribute tasks by dependencies · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 845,
        "issue": 1102,
        "title": "Sharing betweens without common writing rights",
        "checks": [
          "Sharing betweens without common writing rights · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 846,
        "issue": 1103,
        "title": "Report deviations from the scheduled file list",
        "checks": [
          "Report deviations from the scheduled file list · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 847,
        "issue": 1104,
        "title": "Combining Candidates in Integration Copy",
        "checks": [
          "Combining Candidates in Integration Copy · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 848,
        "issue": 1105,
        "title": "Start joint tests at the combined stand",
        "checks": [
          "Start joint tests at the combined stand · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 849,
        "issue": 1106,
        "title": "Conflict handed over to the responsible team",
        "checks": [
          "Conflict handed over to the responsible team · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 850,
        "issue": 1107,
        "title": "Check the sequence of integration PRs",
        "checks": [
          "Check the sequence of integration PRs · Initial state and observed result",
          "Check overlaps of the amended contracts and integration order of the third candidate.",
          "Two conflict-free changes run in parallel. A third change to the same contract will only be released after integration.",
        ],
      },
      {
        "phase": 851,
        "issue": 1108,
        "title": "Compare Local Issue Drafts with Remote Version",
        "checks": [
          "Compare Local Issue Drafts with Remote Version · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 852,
        "issue": 1109,
        "title": "Suggest duplicate error reports",
        "checks": [
          "Suggest duplicate error reports · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 853,
        "issue": 1110,
        "title": "Reconcile branch base and main branch",
        "checks": [
          "Reconcile branch base and main branch · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 854,
        "issue": 1111,
        "title": "Derive PR description from real tests",
        "checks": [
          "Derive PR description from real tests · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 855,
        "issue": 1112,
        "title": "Show stacked PRs as a graph",
        "checks": [
          "Show stacked PRs as a graph · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 856,
        "issue": 1113,
        "title": "Marking validated reviews per file",
        "checks": [
          "Marking validated reviews per file · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 857,
        "issue": 1114,
        "title": "Bringing together check runs and status contexts",
        "checks": [
          "Bringing together check runs and status contexts · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 858,
        "issue": 1115,
        "title": "Separate Runner Failure from Test Errors",
        "checks": [
          "Separate Runner Failure from Test Errors · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 859,
        "issue": 1116,
        "title": "Check planned heads immediately before Merge",
        "checks": [
          "Check planned heads immediately before Merge · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 860,
        "issue": 1117,
        "title": "Result after merge versus target tree",
        "checks": [
          "Result after merge versus target tree · Initial state and observed result",
          "Review commit after a change, compare current head and reschedule merged PRs.",
          "A subsequently supplemented amendment invalidates the test concerned. An already merged PR is not rescheduled.",
        ],
      },
      {
        "phase": 861,
        "issue": 1118,
        "title": "Dissolve Workspace with Dart CLI",
        "checks": [
          "Dissolve Workspace with Dart CLI · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 862,
        "issue": 1119,
        "title": "Contradictory Constraints Explain",
        "checks": [
          "Contradictory Constraints Explain · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 863,
        "issue": 1120,
        "title": "Connect local paths with packet identifier",
        "checks": [
          "Connect local paths with packet identifier · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 864,
        "issue": 1121,
        "title": "Report overdue overrides",
        "checks": [
          "Report overdue overrides · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 865,
        "issue": 1122,
        "title": "Group Transitive Upgrades by Cause",
        "checks": [
          "Group Transitive Upgrades by Cause · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 866,
        "issue": 1123,
        "title": "Testing minimum versions in temporary workspace",
        "checks": [
          "Testing minimum versions in temporary workspace · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 867,
        "issue": 1124,
        "title": "Separate Generator Changes from Source Patch",
        "checks": [
          "Separate Generator Changes from Source Patch · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 868,
        "issue": 1125,
        "title": "Testing consumers with local candidates",
        "checks": [
          "Testing consumers with local candidates · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 869,
        "issue": 1126,
        "title": "Plan migration by dependency order",
        "checks": [
          "Plan migration by dependency order · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 870,
        "issue": 1127,
        "title": "Testing the return of the previous lock file",
        "checks": [
          "Testing the return of the previous lock file · Initial state and observed result",
          "The actually tested consumers each with the candidate ID prove.",
          "A package update is not considered compatible until all affected consumers have tested the same candidate.",
        ],
      },
      {
        "phase": 871,
        "issue": 1129,
        "title": "Derive Public API from Analyzer",
        "checks": [
          "Derive Public API from Analyzer · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 872,
        "issue": 1128,
        "title": "Marking Breaking Changes from Signatures",
        "checks": [
          "Marking Breaking Changes from Signatures · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 873,
        "issue": 1130,
        "title": "SemVer proposal with reasons to spend",
        "checks": [
          "SemVer proposal with reasons to spend · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 874,
        "issue": 1131,
        "title": "Create a changelog with migration instructions",
        "checks": [
          "Create a changelog with migration instructions · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 875,
        "issue": 1133,
        "title": "Create Dartdoc in a clean copy",
        "checks": [
          "Create Dartdoc in a clean copy · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 876,
        "issue": 1132,
        "title": "Running README Examples as Tests",
        "checks": [
          "Running README Examples as Tests · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 877,
        "issue": 1134,
        "title": "Starting an example app with path dependency",
        "checks": [
          "Starting an example app with path dependency · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 878,
        "issue": 1135,
        "title": "Compare license texts and package files",
        "checks": [
          "Compare license texts and package files · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 879,
        "issue": 1136,
        "title": "Capture Publish-Dry-Run with Warnings",
        "checks": [
          "Capture Publish-Dry-Run with Warnings · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 880,
        "issue": 1137,
        "title": "Remove the package without upload",
        "checks": [
          "Remove the package without upload · Initial state and observed result",
          "Prove package version of the sample app and excluded publication.",
          "A foreign example project can use the candidate locally. Publication remains a separate step.",
        ],
      },
      {
        "phase": 881,
        "issue": 1138,
        "title": "Fix tool sources and checksums",
        "checks": [
          "Fix tool sources and checksums · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 882,
        "issue": 1139,
        "title": "Inventory of Dart and native libraries",
        "checks": [
          "Inventory of Dart and native libraries · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 883,
        "issue": 1140,
        "title": "Output the list of components as an SPDX file",
        "checks": [
          "Output the list of components as an SPDX file · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 884,
        "issue": 1141,
        "title": "Matching security messages with platform",
        "checks": [
          "Matching security messages with platform · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 885,
        "issue": 1142,
        "title": "Check files before exporting to local configuration",
        "checks": [
          "Check files before exporting to local configuration · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 886,
        "issue": 1143,
        "title": "Remove Personal Paths from Reports",
        "checks": [
          "Remove Personal Paths from Reports · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 887,
        "issue": 1144,
        "title": "Link build evidence to the source commit",
        "checks": [
          "Link build evidence to the source commit · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 888,
        "issue": 1145,
        "title": "Check external signature against local keychain",
        "checks": [
          "Check external signature against local keychain · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 889,
        "issue": 1146,
        "title": "Locked keys with a deadline",
        "checks": [
          "Locked keys with a deadline · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 890,
        "issue": 1147,
        "title": "Check two builds for reproducible content",
        "checks": [
          "Check two builds for reproducible content · Initial state and observed result",
          "Expected SHA-256-Compare values and key identifiers with actual artifacts.",
          "An exchanged file or a foreign key prevents local transfer. The error calls the affected artifact.",
        ],
      },
      {
        "phase": 891,
        "issue": 1148,
        "title": "Compare version numbers with predecessors",
        "checks": [
          "Compare version numbers with predecessors · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 892,
        "issue": 1149,
        "title": "Check the release branch for permitted addenda",
        "checks": [
          "Check the release branch for permitted addenda · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 893,
        "issue": 1150,
        "title": "Separate signed and unsigned variants",
        "checks": [
          "Separate signed and unsigned variants · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 894,
        "issue": 1151,
        "title": "Repeat screenshots per language",
        "checks": [
          "Repeat screenshots per language · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 895,
        "issue": 1152,
        "title": "Check the standard image dimensions",
        "checks": [
          "Check the standard image dimensions · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 896,
        "issue": 1153,
        "title": "Compare usage instructions against app functions",
        "checks": [
          "Compare usage instructions against app functions · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 897,
        "issue": 1154,
        "title": "Submit data protection questions for confirmation",
        "checks": [
          "Submit data protection questions for confirmation · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 898,
        "issue": 1155,
        "title": "Compare Store Texts with the Last Version",
        "checks": [
          "Compare Store Texts with the Last Version · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 899,
        "issue": 1156,
        "title": "Locally verify signed transfer package",
        "checks": [
          "Locally verify signed transfer package · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
      {
        "phase": 900,
        "issue": 1157,
        "title": "Withdrawal of a release sample",
        "checks": [
          "Withdrawal of a release sample · Initial state and observed result",
          "Per store, record the two package checksums and the last transfer attempt after revocation.",
          "One approved candidate generates a reproducible package per store. Withdrawal of approval shall prevent any further transfer.",
        ],
      },
    ],
  },
  "proof_operations": {
    "title": "Acceptance · Operations 901–1000",
    "cases": [
      {
        "phase": 901,
        "issue": 1158,
        "title": "Manage internal test groups with expiration date",
        "checks": [
          "Manage internal test groups with expiration date · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 902,
        "issue": 1159,
        "title": "Create installation aid per platform",
        "checks": [
          "Create installation aid per platform · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 903,
        "issue": 1160,
        "title": "Connect Build and feedback channel",
        "checks": [
          "Connect Build and feedback channel · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 904,
        "issue": 1161,
        "title": "Capture feedback with user travel",
        "checks": [
          "Capture feedback with user travel · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 905,
        "issue": 1162,
        "title": "Define minimum sample per test group",
        "checks": [
          "Define minimum sample per test group · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 906,
        "issue": 1163,
        "title": "Observe observation windows before expansion",
        "checks": [
          "Observe observation windows before expansion · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 907,
        "issue": 1164,
        "title": "Test termination criteria for real measurements",
        "checks": [
          "Test termination criteria for real measurements · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 908,
        "issue": 1165,
        "title": "Prepare for a previous build",
        "checks": [
          "Prepare for a previous build · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 909,
        "issue": 1166,
        "title": "Checking compatibility of older data readers",
        "checks": [
          "Checking compatibility of older data readers · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 910,
        "issue": 1167,
        "title": "Replaying stopped distribution with checklist",
        "checks": [
          "Replaying stopped distribution with checklist · Initial state and observed result",
          "Evidence error rate, stop limit and opening the current data stock with the pre-version.",
          "A simulated error rate stops the next test group. The previous version still opens the data stock correctly.",
        ],
      },
      {
        "phase": 911,
        "issue": 1168,
        "title": "Importing local Flutter error exports",
        "checks": [
          "Importing local Flutter error exports · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 912,
        "issue": 1169,
        "title": "Classify untreated asynchronous errors",
        "checks": [
          "Classify untreated asynchronous errors · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 913,
        "issue": 1170,
        "title": "Connect Build ID with Debug Symbols",
        "checks": [
          "Connect Build ID with Debug Symbols · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 914,
        "issue": 1171,
        "title": "Dart-Stacktrace symbolize locally",
        "checks": [
          "Dart-Stacktrace symbolize locally · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 915,
        "issue": 1172,
        "title": "Remove Personal Data from Frames",
        "checks": [
          "Remove Personal Data from Frames · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 916,
        "issue": 1173,
        "title": "Form stable error signatures per component",
        "checks": [
          "Form stable error signatures per component · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 917,
        "issue": 1174,
        "title": "Affected sessions instead of raw events count",
        "checks": [
          "Affected sessions instead of raw events count · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 918,
        "issue": 1175,
        "title": "Defining New Regression vs Pre-version",
        "checks": [
          "Defining New Regression vs Pre-version · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 919,
        "issue": 1176,
        "title": "Creating a minimal reproduction project",
        "checks": [
          "Creating a minimal reproduction project · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 920,
        "issue": 1177,
        "title": "Link the failure group to a passing regression test",
        "checks": [
          "Link the failure group to a passing regression test · Initial state and observed result",
          "Build ID, record affected sessions and regression test before and after the fix.",
          "A synthetic crash is assigned to the correct build and backed up by a previously failed test.",
        ],
      },
      {
        "phase": 921,
        "issue": 1178,
        "title": "Capture components with responsible team",
        "checks": [
          "Capture components with responsible team · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 922,
        "issue": 1179,
        "title": "Calculate availability from measurement points",
        "checks": [
          "Calculate availability from measurement points · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 923,
        "issue": 1180,
        "title": "Unknown periods separately",
        "checks": [
          "Unknown periods separately · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 924,
        "issue": 1181,
        "title": "Group disturbances by affected functions",
        "checks": [
          "Group disturbances by affected functions · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 925,
        "issue": 1182,
        "title": "Review the editorial review of a public short report",
        "checks": [
          "Review the editorial review of a public short report · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 926,
        "issue": 1183,
        "title": "Show maintenance windows in local time zone",
        "checks": [
          "Show maintenance windows in local time zone · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 927,
        "issue": 1184,
        "title": "Visibly mark outdated status data",
        "checks": [
          "Visibly mark outdated status data · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 928,
        "issue": 1185,
        "title": "Calculate Remediation Time from Event Sequence",
        "checks": [
          "Calculate Remediation Time from Event Sequence · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 929,
        "issue": 1186,
        "title": "Link follow-up with follow-up",
        "checks": [
          "Link follow-up with follow-up · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 930,
        "issue": 1187,
        "title": "Check status page without internal project data",
        "checks": [
          "Check status page without internal project data · Initial state and observed result",
          "Compare release time and public reporting with internal disruption.",
          "An internal failure appears only after release on the public side. Internal error messages remain private.",
        ],
      },
      {
        "phase": 931,
        "issue": 1188,
        "title": "Maintain product groups for apps and packages",
        "checks": [
          "Maintain product groups for apps and packages · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 932,
        "issue": 1189,
        "title": "Deposit responsibilities and representations",
        "checks": [
          "Deposit responsibilities and representations · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 933,
        "issue": 1190,
        "title": "Record available test times per platform",
        "checks": [
          "Record available test times per platform · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 934,
        "issue": 1191,
        "title": "Take over active task load from queue",
        "checks": [
          "Take over active task load from queue · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 935,
        "issue": 1192,
        "title": "Connecting delivery dates with dependencies",
        "checks": [
          "Connecting delivery dates with dependencies · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 936,
        "issue": 1193,
        "title": "Calculate critical path with buffers",
        "checks": [
          "Calculate critical path with buffers · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 937,
        "issue": 1194,
        "title": "Evaluate additional runner as a scenario",
        "checks": [
          "Evaluate additional runner as a scenario · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 938,
        "issue": 1195,
        "title": "Split costs for shared builds",
        "checks": [
          "Split costs for shared builds · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 939,
        "issue": 1196,
        "title": "Create project transfer with open reviews",
        "checks": [
          "Create project transfer with open reviews · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 940,
        "issue": 1197,
        "title": "Testing key figures against role rights",
        "checks": [
          "Testing key figures against role rights · Initial state and observed result",
          "Compare per role allowed and visible projects as well as sums of detailed values.",
          "Two roles see only permitted projects. Buzz and detail views match the visible data.",
        ],
      },
      {
        "phase": 941,
        "issue": 1198,
        "title": "Select fixed-size settlement contracts",
        "checks": [
          "Select fixed-size settlement contracts · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 942,
        "issue": 1199,
        "title": "Measure manual processing time separately",
        "checks": [
          "Measure manual processing time separately · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 943,
        "issue": 1200,
        "title": "Record waiting time before runner start",
        "checks": [
          "Record waiting time before runner start · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 944,
        "issue": 1201,
        "title": "Import tool costs per attempt",
        "checks": [
          "Import tool costs per attempt · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 945,
        "issue": 1202,
        "title": "Include rework and repetition",
        "checks": [
          "Include rework and repetition · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 946,
        "issue": 1203,
        "title": "Classify found errors by severity",
        "checks": [
          "Classify found errors by severity · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 947,
        "issue": 1204,
        "title": "Marking false reports by review",
        "checks": [
          "Marking false reports by review · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 948,
        "issue": 1205,
        "title": "Marking measurement series with small samples",
        "checks": [
          "Marking measurement series with small samples · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 949,
        "issue": 1206,
        "title": "Triggering a budget warning before further running",
        "checks": [
          "Triggering a budget warning before further running · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 950,
        "issue": 1207,
        "title": "Calculate benefits over initial measurement",
        "checks": [
          "Calculate benefits over initial measurement · Initial state and observed result",
          "Time savings for identical tasks including rework and waiting time.",
          "A comparison shows time gain and follow-up costs for identical tasks. Missing data is not counted as savings.",
        ],
      },
      {
        "phase": 951,
        "issue": 1208,
        "title": "Link error types to manuals",
        "checks": [
          "Link error types to manuals · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 952,
        "issue": 1209,
        "title": "Versioning proven repair steps",
        "checks": [
          "Versioning proven repair steps · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 953,
        "issue": 1210,
        "title": "Instructions for binding to suitable SDK stands",
        "checks": [
          "Instructions for binding to suitable SDK stands · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 954,
        "issue": 1211,
        "title": "Automatically highlight outdated examples",
        "checks": [
          "Automatically highlight outdated examples · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 955,
        "issue": 1212,
        "title": "Search for stackframes and diagnostic codes",
        "checks": [
          "Search for stackframes and diagnostic codes · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 956,
        "issue": 1213,
        "title": "Filter hits by platform and project",
        "checks": [
          "Filter hits by platform and project · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 957,
        "issue": 1214,
        "title": "Showing Stepwise Troubleshooting in the Dashboard",
        "checks": [
          "Showing Stepwise Troubleshooting in the Dashboard · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 958,
        "issue": 1215,
        "title": "Accepting success or discontinuation of instructions",
        "checks": [
          "Accepting success or discontinuation of instructions · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 959,
        "issue": 1216,
        "title": "Adopt recurring questions in templates",
        "checks": [
          "Adopt recurring questions in templates · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 960,
        "issue": 1217,
        "title": "Performing Unaccompanied Entry with Test Person",
        "checks": [
          "Performing Unaccompanied Entry with Test Person · Initial state and observed result",
          "Accompany new users from error message to verified solution and record need for help.",
          "A new person finds from the failed run to the verified solution all the necessary steps without internal help.",
        ],
      },
      {
        "phase": 961,
        "issue": 1218,
        "title": "Classify profile stock by protection need",
        "checks": [
          "Classify profile stock by protection need · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 962,
        "issue": 1219,
        "title": "Exclude local access data of exports",
        "checks": [
          "Exclude local access data of exports · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 963,
        "issue": 1220,
        "title": "Create a consistent SQLite backup in operation",
        "checks": [
          "Create a consistent SQLite backup in operation · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 964,
        "issue": 1221,
        "title": "Assign artifacts by manifest",
        "checks": [
          "Assign artifacts by manifest · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 965,
        "issue": 1222,
        "title": "Adjust retention to the storage limit",
        "checks": [
          "Adjust retention to the storage limit · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 966,
        "issue": 1223,
        "title": "Starting recovery in a separate profile",
        "checks": [
          "Starting recovery in a separate profile · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 967,
        "issue": 1224,
        "title": "Testing the change of scheme on backup copy",
        "checks": [
          "Testing the change of scheme on backup copy · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 968,
        "issue": 1225,
        "title": "Compare Open Receipts with Runners",
        "checks": [
          "Compare Open Receipts with Runners · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 969,
        "issue": 1226,
        "title": "Measure recovery time and data loss",
        "checks": [
          "Measure recovery time and data loss · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 970,
        "issue": 1227,
        "title": "Repeat the reversal independently",
        "checks": [
          "Repeat the reversal independently · Initial state and observed result",
          "Compare open orders before and after restoration as well as multiple actions.",
          "After a simulated computer loss, a fresh profile starts with the same open jobs. No action is triggered twice.",
        ],
      },
      {
        "phase": 971,
        "issue": 1228,
        "title": "Form load profile from anonymized order sizes",
        "checks": [
          "Form load profile from anonymized order sizes · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 972,
        "issue": 1229,
        "title": "Run multiple web sessions in parallel",
        "checks": [
          "Run multiple web sessions in parallel · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 973,
        "issue": 1230,
        "title": "Windows Engine repeatedly start and stop",
        "checks": [
          "Windows Engine repeatedly start and stop · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 974,
        "issue": 1231,
        "title": "Loading large git histories gradually",
        "checks": [
          "Loading large git histories gradually · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 975,
        "issue": 1232,
        "title": "Scarce storage space during export simulating",
        "checks": [
          "Scarce storage space during export simulating · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 976,
        "issue": 1233,
        "title": "Reset network interruption during upload",
        "checks": [
          "Reset network interruption during upload · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 977,
        "issue": 1234,
        "title": "Detecting time delay between computers",
        "checks": [
          "Detecting time delay between computers · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 978,
        "issue": 1235,
        "title": "Overloaded runners in controlled relief",
        "checks": [
          "Overloaded runners in controlled relief · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 979,
        "issue": 1236,
        "title": "Check restart after forced process end",
        "checks": [
          "Check restart after forced process end · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 980,
        "issue": 1237,
        "title": "Evaluate long-term measurement with error protocol",
        "checks": [
          "Evaluate long-term measurement with error protocol · Initial state and observed result",
          "Match peak values for memory and waiting time as well as the queue after restart.",
          "A long mixed operation with failures remains in the agreed resource budget. After restart, queue and reports match.",
        ],
      },
      {
        "phase": 981,
        "issue": 1238,
        "title": "Re-fixing representative projects",
        "checks": [
          "Re-fixing representative projects · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 982,
        "issue": 1239,
        "title": "Setting up a new Windows test profile",
        "checks": [
          "Setting up a new Windows test profile · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 983,
        "issue": 1240,
        "title": "Start browser profiles without an existing session",
        "checks": [
          "Start browser profiles without an existing session · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 984,
        "issue": 1244,
        "title": "Create starters with local memory",
        "checks": [
          "Create starters with local memory · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 985,
        "issue": 1245,
        "title": "Feature in bestehende App integrate",
        "checks": [
          "Feature in bestehende App integrate · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 986,
        "issue": 1243,
        "title": "Executing Packet Migration via Two Consumers",
        "checks": [
          "Executing Packet Migration via Two Consumers · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 987,
        "issue": 1242,
        "title": "Runners canceled during the removal",
        "checks": [
          "Runners canceled during the removal · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 988,
        "issue": 1241,
        "title": "Board from backup restore",
        "checks": [
          "Board from backup restore · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 989,
        "issue": 1246,
        "title": "Checking transfer package with full origin",
        "checks": [
          "Checking transfer package with full origin · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 990,
        "issue": 1247,
        "title": "Independent verification report with residual deficiencies",
        "checks": [
          "Independent verification report with residual deficiencies · Initial state and observed result",
          "Document the identity of the independent audit, lack of evidence and impact on the recommendation.",
          "A second person operates a fresh system and documents unresolved blockers. A missing mandatory document prevents the recommendation.",
        ],
      },
      {
        "phase": 991,
        "issue": 1248,
        "title": "Consolidate acceptance criteria from all stages",
        "checks": [
          "Consolidate acceptance criteria from all stages · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 992,
        "issue": 1249,
        "title": "Compare evidence with current source status",
        "checks": [
          "Compare evidence with current source status · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 993,
        "issue": 1250,
        "title": "Marking missing or obsolete tests",
        "checks": [
          "Marking missing or obsolete tests · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 994,
        "issue": 1251,
        "title": "Operating expenses compared to phase 500 vergleichen",
        "checks": [
          "Operating expenses compared to phase 500 vergleichen · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 995,
        "issue": 1252,
        "title": "Limiting platforms with residual problems",
        "checks": [
          "Limiting platforms with residual problems · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 996,
        "issue": 1253,
        "title": "Linking open risks with decision makers",
        "checks": [
          "Linking open risks with decision makers · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 997,
        "issue": 1254,
        "title": "Confirming the way back for each target platform",
        "checks": [
          "Confirming the way back for each target platform · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 998,
        "issue": 1255,
        "title": "Final check the installation and operation manual",
        "checks": [
          "Final check the installation and operation manual · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 999,
        "issue": 1256,
        "title": "Recommendation for release independently",
        "checks": [
          "Recommendation for release independently · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
      {
        "phase": 1000,
        "issue": 1257,
        "title": "Deciding on release, rework or stopping",
        "checks": [
          "Deciding on release, rework or stopping · Initial state and observed result",
          "Human decision and for each released platform record proof, limits and return.",
          "Phase 1000 ends with a documented human decision including evidence, limits and return path for each released target platform.",
        ],
      },
    ],
  },
};
const labIssues = {
  "221": {
    "title": "Architecture and Features",
    "issues": [425, 426, 427, 428, 429, 430, 431, 432, 433, 434],
  },
  "231": {
    "title": "Navigation and Deep Links",
    "issues": [435, 436, 437, 438, 439, 440, 441, 442, 443, 444],
  },
  "241": {
    "title": "Design system and components",
    "issues": [445, 446, 447, 448, 449, 450, 451, 452, 453, 454],
  },
  "251": {
    "title": "Accessibility in everyday life",
    "issues": [455, 456, 457, 458, 460, 459, 461, 462, 463, 464],
  },
  "261": {
    "title": "Internationalisation",
    "issues": [465, 466, 467, 468, 469, 470, 471, 472, 473, 474],
  },
  "271": {
    "title": "Data management and migration",
    "issues": [475, 476, 477, 478, 479, 480, 481, 482, 483, 484],
  },
  "281": {
    "title": "Offline operation and synchronisation",
    "issues": [485, 486, 487, 488, 489, 490, 491, 492, 494, 495],
  },
  "291": {
    "title": "API contracts and test servers",
    "issues": [498, 500, 499, 501, 503, 505, 507, 509, 511, 513],
  },
  "301": {
    "title": "Test strategy and test data",
    "issues": [493, 496, 497, 502, 504, 506, 508, 510, 512, 514],
  },
  "311": {
    "title": "Visual testing",
    "issues": [515, 516, 517, 518, 519, 520, 521, 522, 523, 524],
  },
  "321": {
    "title": "Performance and resources",
    "issues": [525, 526, 527, 528, 529, 530, 531, 532, 533, 534],
  },
  "331": {
    "title": "Android development",
    "issues": [535, 536, 537, 539, 541, 545, 542, 544, 549, 548],
  },
  "341": {
    "title": "iOS and macOS",
    "issues": [554, 557, 560, 562, 563, 566, 567, 570, 571, 575],
  },
  "351": {
    "title": "Web and desktop",
    "issues": [577, 580, 581, 584, 585, 586, 588, 590, 595, 592],
  },
  "361": {
    "title": "Devices and platform channels",
    "issues": [596, 599, 601, 602, 605, 606, 609, 610, 613, 615],
  },
  "371": {
    "title": "Package maintenance in Monorepo",
    "issues": [616, 620, 618, 623, 625, 628, 627, 630, 632, 635],
  },
  "381": {
    "title": "Documentation and package quality",
    "issues": [634, 638, 639, 644, 641, 645, 648, 649, 653, 656],
  },
  "391": {
    "title": "Supply chain and project protection",
    "issues": [658, 662, 661, 665, 666, 674, 667, 669, 671, 676],
  },
  "401": {
    "title": "Orders from product goals",
    "issues": [540, 538, 543, 547, 546, 551, 552, 553, 556, 558],
  },
  "411": {
    "title": "Worker and agent control",
    "issues": [559, 561, 564, 565, 568, 569, 572, 573, 574, 576],
  },
  "421": {
    "title": "Isolated development environments",
    "issues": [578, 579, 582, 583, 587, 589, 593, 591, 594, 598],
  },
  "431": {
    "title": "GitHub and cooperation",
    "issues": [597, 603, 600, 604, 607, 608, 611, 612, 617, 614],
  },
  "441": {
    "title": "Build and distribution",
    "issues": [619, 622, 621, 624, 626, 631, 629, 633, 637, 636],
  },
  "451": {
    "title": "Store preparation",
    "issues": [640, 642, 643, 647, 646, 650, 651, 652, 654, 655],
  },
  "461": {
    "title": "Operation and error diagnosis",
    "issues": [657, 659, 660, 663, 664, 668, 672, 670, 675, 677],
  },
  "471": {
    "title": "Team and project portfolio",
    "issues": [678, 679, 680, 682, 681, 683, 684, 685, 686, 687],
  },
  "481": {
    "title": "Factory operation and restoration",
    "issues": [688, 689, 690, 692, 691, 693, 694, 695, 696, 697],
  },
  "491": {
    "title": "Total and reference projects",
    "issues": [698, 699, 700, 701, 702, 703, 704, 705, 706, 707],
  },
};
const reviewGroups = [
  {
    "start": 208,
    "stop": 211,
    "title": "Project terminal",
    "risk": "Orders and Confidential Expenditure",
  },
  {"start": 211, "stop": 221, "title": "Project templates", "risk": null},
  {
    "start": 221,
    "stop": 231,
    "title": "Architecture and Features",
    "risk": null,
  },
  {
    "start": 231,
    "stop": 241,
    "title": "Navigation and Deep Links",
    "risk": null,
  },
  {
    "start": 241,
    "stop": 251,
    "title": "Design system and components",
    "risk": null,
  },
  {
    "start": 251,
    "stop": 261,
    "title": "Accessibility in everyday life",
    "risk": null,
  },
  {"start": 261, "stop": 271, "title": "Internationalisation", "risk": null},
  {
    "start": 271,
    "stop": 281,
    "title": "Data management and migration",
    "risk": "Data Losses in Migration",
  },
  {
    "start": 281,
    "stop": 291,
    "title": "Offline operation and synchronisation",
    "risk": "Data loss in reconciliation",
  },
  {
    "start": 291,
    "stop": 301,
    "title": "API contracts and test servers",
    "risk": null,
  },
  {
    "start": 301,
    "stop": 311,
    "title": "Test strategy and test data",
    "risk": null,
  },
  {"start": 311, "stop": 321, "title": "Visual testing", "risk": null},
  {
    "start": 321,
    "stop": 331,
    "title": "Performance and resources",
    "risk": null,
  },
  {"start": 331, "stop": 341, "title": "Android development", "risk": null},
  {"start": 341, "stop": 351, "title": "iOS and macOS", "risk": null},
  {"start": 351, "stop": 361, "title": "Web and desktop", "risk": null},
  {
    "start": 361,
    "stop": 371,
    "title": "Devices and platform channels",
    "risk": null,
  },
  {
    "start": 371,
    "stop": 381,
    "title": "Package maintenance in Monorepo",
    "risk": null,
  },
  {
    "start": 381,
    "stop": 391,
    "title": "Documentation and package quality",
    "risk": null,
  },
  {
    "start": 391,
    "stop": 401,
    "title": "Supply chain and project protection",
    "risk": "Supply chain integrity",
  },
  {
    "start": 401,
    "stop": 411,
    "title": "Orders from product goals",
    "risk": null,
  },
  {
    "start": 411,
    "stop": 421,
    "title": "Worker and agent control",
    "risk": "Execution by Worker",
  },
  {
    "start": 421,
    "stop": 431,
    "title": "Isolated development environments",
    "risk": "Isolation of the checkout",
  },
  {"start": 431, "stop": 441, "title": "GitHub and cooperation", "risk": null},
  {
    "start": 441,
    "stop": 451,
    "title": "Build and distribution",
    "risk": "Distribution of artefacts",
  },
  {"start": 451, "stop": 461, "title": "Store preparation", "risk": null},
  {
    "start": 461,
    "stop": 471,
    "title": "Operation and error diagnosis",
    "risk": null,
  },
  {
    "start": 471,
    "stop": 481,
    "title": "Team and project portfolio",
    "risk": null,
  },
  {
    "start": 481,
    "stop": 491,
    "title": "Factory operation and restoration",
    "risk": "Recoverability",
  },
  {
    "start": 491,
    "stop": 501,
    "title": "Total and reference projects",
    "risk": "Total acceptance",
  },
];
