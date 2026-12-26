---
name: working-agreement
description: Use on every dispatch, before changes, at stage boundaries and at handoff.
---
# Required workflow

- Report progress, blockers and handoff in English on the original issue. Include the repository, issue, current stage, branch and last reviewed commit.
- Change only the selected repository. Keep the draft on `factory/<issue-number>-<slug>`. Write Conventional Commits in English.
- Never read or expose secrets or access production services. Obtain separate approval for new dependencies, incompatible changes and releases. Never merge or publish on your own.
- Check for new maintainer comments before each change and after each review. On `@warp cancel`, stop changes, end checks you started and report the last known state.
- Respect the time, review and repair limits in project routing. Stop at the limit. Check any agreed budget before starting. Ask first if a binding cost limit cannot be measured.
- For failures, record the stage, command, exit code, cause, fix and next step. Never report skipped checks as passed.
