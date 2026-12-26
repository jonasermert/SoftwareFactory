# Operations with own data

In Web or Windows, open the respective phase and replace the sample data.

- 297 assumes under latest an object with id. The output separates delayed and cancelled requests.
- 299 accepts an object under required with commit as a full SHA and operations as a list. backend assigns each stand the supported operations.
- 304 Takes a number for seed or `{"start":"2026-01-01","value":42}` an. Each created reference points to an earlier data set.
- 310 Takes an object with project, changed, selected under runs, allTests and history an. Each historical entry contains project, commit, changed, selected, failed and complete. Missed errors force complete selection for the same paths.
- 329 assumes for values an object with samples. Pro Measurement value and, if excluded, give a justification in exclude. All raw values remain visible.
- 330 Compares only suitable devices, scenarios and revisions. Missing measurement values make the evaluation fail.

```json
{"limits":{"device":"tablet","journey":"start","revision":1,"thresholds":{"startMs":300,"frameMs":16,"bytes":1000000}},"values":{"device":"tablet","journey":"start","revision":1,"measured":{"startMs":250,"frameMs":19,"bytes":900000}}}
```
