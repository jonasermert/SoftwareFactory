# Phase 61 · Detect GitHub Actions failures before first test step

Under **Operations → GitHub Actions** Read a run by ID. Requirements are the existing project connection and action reading rights. The search records the last attempt with up to 100 Jobs. The dashboard distinguishes pre-start errors, broken and skipped jobs, queues and failed steps. GitHub messages with possible paths or secrets are discarded.

Real sample for commit 4ee4282a0fe7411e4df144b8c192a171d14bb987 · Web with five failures before the first step and Windows with such failure and skipped publication. For these runs, the cause is unknown.
