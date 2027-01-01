# Provide local proof

Review and redact each file before approving the plan. The CLI checks file names and SHA-256 digests. These checks cannot identify confidential content.

```sh
factory evidence-handoff ./evidence plan.json ../handoff --cache ../before/data
```

Set `project`, a Unix timestamp in `before` and an `entries` array in the JSON plan. Each entry supplies `project`, `finished` as a Unix timestamp, a relative `name`, a lowercase SHA-256 digest in `sha256` and three booleans. Only entries in this project with `finished < before`, `approved` and `complete` set to true and `referenced` set to false are eligible. Use letters A–Z or a–z, digits, hyphens and underscores in path components and a final `.md`, `.txt` or `.json` extension. Separate directories with `/`.

The destination must be new, outside the source, with an existing parent directory. The optional cache must contain exactly the eligible files with matching hashes. A missing file, extra file, link or changed digest forces a rebuild from the originals. The command checks each copy and the staged inventory before publishing `manifest.json` and `data/` together. Editing a copy leaves the originals untouched.

Use phase 427 to compare expected and actual hashes and phase 488 to preview the archive.
