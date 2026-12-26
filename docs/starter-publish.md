# Taking over the project

Check for the [Isolated generation](starter-build.md) the file list. The destination folder is exclusively configured from the host `FACTORY_STARTER_ROOT` and derived from the validated package name. As admin, enter this name again and select **Taking over the project**.

The factory compares template, run, configuration and file checksums. An exclusive renaming prevents a competitively created folder from being replaced. If the target is occupied or the host does not support this operation, the project remains in the preview. The acquisition does not carry out a push or registration.

Check the project locally. Once you have your own Git-Commit and a suitable Origin, you can register from Phase in the Factory 96 prepare. Replace the sample values with your own registrable repository.

```sh
python -m scripts.extensions.p096 /pfad/field_notes YOUR_ACCOUNT/field_notes --key field-notes --scope "Note-taking app"
```

Only the new call with `--confirm` and the displayed checksum changes the project register.
