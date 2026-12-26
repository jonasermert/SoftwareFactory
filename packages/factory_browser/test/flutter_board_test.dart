import 'dart:io';

import 'package:factory_browser/fresh_profile.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'flutter_browsers.dart';

void main() {
  final env = Platform.environment;
  final full = env['FACTORY_WEB_ACCEPTANCE'] == '1';
  final selected = full ? requiredBrowsers(env) : const {'chromium': ''};
  for (final entry in selected.entries) {
    final engine = entry.key;
    for (final views in [true, false]) {
      final title = views
          ? 'private sprint and viewer filters across sign-in and reload'
          : 'touch board, task dependencies and conflicting edits';
      test(
        '$engine · $title',
        () async {
          if ((env['FACTORY_GITHUB'] ?? '').isNotEmpty ||
              (env['FACTORY_WEB_CHECKOUTS'] ?? '').isNotEmpty) {
            fail('Use a clean fixture environment without external services');
          }
          final root = Directory('../..').absolute;
          final result = await freshProfile(
            root,
            Directory(
              p.join(
                root.path,
                'apps',
                'factory_dashboard',
                'build',
                'dart-web',
              ),
            ),
            engine: engine,
            executable: entry.value,
            checkBoard: !views,
            checkViews: views,
          );
          expect(result['freshContexts'], views ? 1 : 2);
          final checks = views
              ? [
                  'sprintTransfer',
                  'closedStartupView',
                  'scopedViewer',
                  'profileRejection',
                  'personalFilters',
                ]
              : [
                  'mobileTasks',
                  'taskDependencies',
                  'concurrentEdit',
                  'activityRead',
                ];
          for (final check in checks) {
            expect(result[check], isTrue, reason: check);
          }
          expect(result.containsKey('backupAndImport'), isFalse);
        },
        skip: full
            ? false
            : 'Requires compiled Flutter and an installed browser',
        timeout: const Timeout(Duration(minutes: 5)),
      );
    }
  }
}
