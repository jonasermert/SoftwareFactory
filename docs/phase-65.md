# Phase 65 · Locally reproduce a failed test run

Under **Operations → Re-adjusting errors** export the package of a failed Git step. `factory reproduce FILE DIR` only checks project, checksums and environment. Add `--run whitespace`, `--run tree` or `--run commit` to run the step named in the package. If you changed the commit on purpose, also add `--corrected`.

Compare the JSON output in the same area with the original run. Misrecognition refers to the failed action class. Test case with intentionally faulty empty space, corrected follow-up commit and manipulated package passed.
