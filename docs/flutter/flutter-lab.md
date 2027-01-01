# Flutter tests from phase 221

Opening **Tasks → Approval center → Operations** in web or windows. Select your project and a numbered area. Each card contains the link to the issue and a JSON sample. An area appears as soon as its module is installed.

1. With **Example of how to** see the evaluation of synthetic data. It is not stored.
2. Replace the sample data with cleaned data from your project. **Evaluating your own data** Creates a preview. The output is based on the delivered values. For source codes, these are static pre-testing that do not replace a full analyzer or SDK test.
3. **Save in the project** keep up to ten results versions per project and phase with input checksum. Do not enter access data, personal data or unpublished secrets. Results may contain input fields. All with project access can read stored results.
4. Over **Export report** You get the full result. The view shows a shortened section.

The CLI uses the same evaluations. An example of architectural rules comparison

```sh
dart run packages/factory_cli/bin/factory.dart lab 221 --example > layers.json
dart run packages/factory_cli/bin/factory.dart lab 221 layers.json
(cd extensions/factory_reports && dart test test/labs/lab_test.dart test/labs/lab_edges_test.dart)
```

The tools provide designs, calculations, local simulations and comparisons. They do not execute commands from the input data and do not make a release decision. A green example test only occupies the tested computation path. For acceptance, the conditions of the respective phase are relevant.
