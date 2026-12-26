# Isolated Flutter generation

Lay a [Vorlage](starters.md) in the data profile and save a [Draft](starter-options.md). Two absolute paths are required for the factory process.

- `FACTORY_FLUTTER_SDK` points to the trusted SDK with `bin/flutter` or `bin/flutter.bat`.
- `FACTORY_STARTER_ROOT` Points to an existing, empty or dedicated project folder outside the SDK. Only the service account should be able to write there.
- Optional bindet `FACTORY_FLUTTER_REVISION` the generation to an expected complete framework revision. Without this information, the factory checks structure and version output, but no external origin.

Open as an admin **Operations → Project templates → Isolated**. The factory starts in the background `flutter create --no-pub --empty` in the temporary subdirectory. The files of the template replace starter files of the same name there. No template hooks or generated apps are running. A temporary checkout does not offer an operating system sandbox. Use trusted templates.

Update the check operation for result and file checksums. A preview shall be 30 Minutes. **Breaking off or discarding** stops work or removes the preview. In case of a hard host abort, temporary folders may be left behind. A final project folder is only created by a separate takeover.
