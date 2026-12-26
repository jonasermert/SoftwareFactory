# Committed inputs for a worker

Choose the role, allowed tools, paths and budgets on the trusted host. Record the full commit SHA in the plan. Review the complete plan, including all requested files, with `factory worker-scope FILE`. Keep the approved plan hash independently.

```sh
dart run packages/factory_cli/bin/factory.dart worker-bundle ../app plan.json ../inputs --approved "$PLAN_SHA" --limit 16777216 --seconds 60
```

The command stages only approved regular files from that commit. It preserves binary payloads and excludes Git metadata, local changes, links, generated build folders and common secret files including keystores. A changed revision, missing approval, exhausted budget or occupied output path prevents installation. The output must be a new directory outside the checkout.

The command does not launch a worker. Run downstream jobs in a separate, isolated environment.
