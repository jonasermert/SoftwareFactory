# Check mandatory sources and permissions in the worker selection

The test modes shall be 411–420 Selection. The checks use the same input fields in Web and Windows.

Specify the tools required under profile.required. Mandatory sources are given true in the fifth position and are scheduled before optional examples. A missing or too large mandatory source blocks the selection. For 415 Specify the permitted effects separately from the catalogue.

```json
{"calls":[["build","app"]],"registry":{"permissions":["read"],"tools":{"build":["write"]}}}
```

416 compares files with the list diff in the transfer object. An incomplete test suite does not count as comparable. The preview does not start work processes.
