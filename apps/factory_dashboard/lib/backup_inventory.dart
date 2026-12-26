// Both desktop storage and the web backup API list these three kinds.
// Migration copies must stay outside the selectable inventory.
final _snapshotName = RegExp(
  r'^(daily|manual|before-restore)-[0-9]{8}-[0-9]{6}-[a-f0-9]{8}\.sqlite3$',
);

void recordBackupName(Object? name, Set<String> seen) {
  if (name is! String || !_snapshotName.hasMatch(name) || !seen.add(name)) {
    throw const FormatException('Invalid or duplicate backup name');
  }
}
