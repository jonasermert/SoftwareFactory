# Reconcile open issues and test operation

Entering is a local list from GitHub. In the repository with the GitHub CLI under macOS Or running Linux.

```sh
gh issue list --repo jonasermert/softwarefactory --state open --limit 2000 --json number,title,state > ../issues.json
dart run packages/factory_cli/bin/factory.dart phase-queue ../issues.json > ../review.json
```

The second call reads only the file and the installed catalog. It knows 39 early test goals and the phases 221–1000. An open entry is only assigned if both the phase in the title and the issue number fit the catalog. Foreign titles and missing assignments appear under unresolved. Duplicate numbers and invalid data lead to termination. Closed Issues Stay Out of the Work List.

The assignment contains the link and area in the test operation for each issue. For phases 221–500, the area leads to the laboratory evaluation. Record evidence from people under **Evidence 208–500**. For 541–570, **Acceptance · Acquisition and generator** contains the thirty project cards. The input format of the block test provides, for example `dart run packages/factory_cli/bin/factory.dart trial 561 --example`.

An empty error report relates exclusively to the delivered file. The CLI cannot detect a cut-off export. When the selected upper limit is reached, complete the export. There is no automatic issue closure and no release.
