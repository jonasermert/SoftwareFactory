# Phase 55 · Unstable tests and recurring errors

Under **Operations → Test stability** Read in a JSON list with one entry each per test run. Example of data format

```json
[{"test":"layout","commit":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","platform":"linux-x64","sdk":"Flutter 3.41","run":"r1","result":"failed"}]
```

Only two comparable complete runs with at least one error appear. A change between passed and failed is marked separately. Cancelled and incomplete do not count. **Preparing the task** shows the locations before the one-time takeover into the local board. There is no automatic repetition.
