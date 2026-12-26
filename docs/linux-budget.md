# Local Flutter process limits

On Linux or macOS choose a trusted checkout and a separate output directory. Flutter runs in the checkout with the current account's permissions. It can change generated files and resolve dependencies. The Dart operator starts a dedicated POSIX session for `flutter test --machine`. Each run has a private directory with raw `events.jsonl`, `stderr.log` and a final `result.json`.

```sh
factory local-test-run ../app ../runs --seconds 900
factory local-test-run ../app ../runs --seconds 900 --cpu-seconds 600 --memory-mib 8192
```

The second command requires Linux with `prlimit`. Supply both CPU seconds and virtual memory in MiB. The limits apply to each process and its descendants inherit them. The SDK can reserve considerably more address space than it uses. Choose values suitable for your SDK.

Expiry, interruption and normal completion all trigger process group cleanup. For a common memory limit across all processes use the [container runner](flutter-container.md). Phase 424 checks intended limits. The Linux tests exercise memory allocation failure alongside a separate run and reacquire an exclusive lock after a deadline.
