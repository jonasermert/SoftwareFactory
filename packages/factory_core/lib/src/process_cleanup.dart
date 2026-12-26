import 'dart:io';

/// Failure to start a platform helper (for example taskkill.exe) must
/// neither leak the direct child nor replace the original cancellation.
Future<void> terminateAndReap(
  Process child,
  Future<void> Function() stopTree,
) async {
  try {
    await stopTree();
  } on Exception {
    // The helper may be unavailable or time out. Reap the child below.
  } finally {
    child.kill(ProcessSignal.sigkill);
    await child.exitCode;
  }
}
