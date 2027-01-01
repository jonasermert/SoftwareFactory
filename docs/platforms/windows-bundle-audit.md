# Offline Windows bundle inspection

Use GNU objdump with PE support for the target architecture. On Linux, a multiarch build may be necessary for Windows ARM64. Resolve the locked workspace and run the check from the repository root.

```sh
flutter pub get --enforce-lockfile
dart run tools/windows/windows_bundle.dart ./portable inventory.json
```

The inventory names one EXE in the bundle root and describes the available VM images. Replace the illustrative digest with the actual image digest and record an independently approved digest. The preflight compares these supplied values. It cannot verify the VM image itself.

```json
{
  "executable": "SoftwareFactory.exe",
  "images": [
    {
      "name": "clean-x64",
      "arch": "x64",
      "clean": true,
      "admin": false,
      "libraries": ["kernel32.dll", "vcruntime140.dll"],
      "sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      "approved": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    }
  ]
}
```

The tool reads the PE machine field and calls `objdump -p` on the executable and every reachable, compatible DLL in its directory. It compares names case-insensitively and visits each library once, including cycles. It rechecks the digest of each inspected file before returning the report. Supported architectures are `x64`, `arm64` and `x86`.

The `imports` array lists the executable's direct imports. Each candidate's `missing` array also covers dependencies of bundled DLLs. For example, when a bundled plugin imports a runtime absent from the package and VM, the runtime appears in `missing`. A linked, ambiguous or incompatible local DLL blocks eligibility even when the VM lists a library with the same name.

A successful match exits with code 0. No eligible image exits with code 1 and includes the report. An inspection failure exits with code 1 without a report. A usage error exits with code 2.

This offline preflight does not execute the package or model the entire Windows loader. It trusts the VM inventory for system libraries. Run the separate Windows installation and restart checks under a standard account to exercise dynamically loaded libraries.
