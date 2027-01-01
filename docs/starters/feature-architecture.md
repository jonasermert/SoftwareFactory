# Architectural examinations 221–230

Select the project and "Architecture and Features" in the test operation. First, run an example. For own data, use the JSON with the actual sources or edges. Check the preview via "Evaluate your own data" and only save it in the project afterwards.

- 221–225 Check layer rules, normalized import targets, cycles, private libraries and Flutter dependencies. For imports, enter the assignment from the package name to the lib directory. The static evaluation covers simple directives. Check Dynamic or conditional exports separately.
- 226 generates a contract proposal with fake and adapter. Carry out the tests in the target project.
- 227 Requires an own ID for each call. A later result with old ID appears under ignored.
- 228 checks direct method references and simple arrow functions in ref.onDispose. Manually check for complex closures.
- 229 Marks paths that have fallen under stales. 230 Separates new, existing and corrected violations.

From `extensions/factory_reports`, run `dart test test/labs/lab_edges_test.dart -n test_feature_architecture` for the named regression cases.
