# Project takeover from Git

```sh
dart run packages/factory_cli/bin/factory.dart intake ../notes
dart run packages/factory_cli/bin/factory.dart intake ../notes --compare ../second-checkout
dart run packages/factory_cli/bin/factory.dart intake ../notes --patch legacy/src/start.dart > ../newline.patch
git -C ../second-checkout apply --check ../newline.patch
```

The scan evaluates only the commit to HEAD. It does not read unversioned files or local changes. It does not start build scripts. Partial packages are assigned to the next higher-level manifest. CODEOWNERS is read in order for simple patterns, the last hit counts. The list of entry points is based on a line check. Check comments, special forms and complex CODEOWNERS patterns manually.

The comparison checks commit, inventory and analysis proposals. For the patch, an explicit, versioned dart file is required. As a first correction, a missing line break at the file end can be suggested. The patch goes to the standard output and can contain source code. An empty output means that this correction is omitted. Choose the destination for export outside of the checkout.
