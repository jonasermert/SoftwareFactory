---
name: evidence-policy
description: Determine required evidence for the current approved contract and SHA.
---
# Audit contract

1. Before the first commit per acceptance criterion, a specific test or
   Manual proof, hold the runner and a coverage limit if necessary.
2. For UI changes, check large font, focus, semantics and narrow widths.
   Use existing gold tests without --update-goldens for visual changes.
   For system boundaries, check the integration path only on shared test devices.
3. Flutter coverage from a new coverage/lcov.info beziehen. Per source file
   and counting the number once. Report hits, total number and agreed limit.
   Blocking the lack of mandatory proof. Leave optional tests visible.
4. Check error paths, resource release, backward compatibility, dependencies
   Documentation in the Diff. In the case of sensitive changes, security is mandatory.
5. Tests, diff and headstand must match. failed entity; or
   Never passes skipped tests. No release for blockades.
