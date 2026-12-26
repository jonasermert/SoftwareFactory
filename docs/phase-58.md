# Phase 58 · Bundle release evidence and parts list per artifact

The Release Manager saves one for each new build proof.json with commit, package versions, lock file checksums, target platform, tool versions and check steps. Under **Operations → Artifacts** Re-check the file and export the report. Missing metadata blocks the positive test result. Existing release check checks the artifact checksum immediately before publication.

Offline with `factory proof MANIFEST ARTIFACT COMMIT` check. The commit must come from an independent source. Manipulated or swapped files and missing reports are rejected. The checksum is not a guarantee of origin.
