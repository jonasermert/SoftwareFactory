import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../checks/check_portable.dart';

void main() {
  final revision = 'a' * 40;
  late Directory bundle;
  late File marker;
  setUp(() {
    bundle = Directory.systemTemp.createTempSync('portable-metadata-');
    marker = File(p.join(bundle.path, 'factory-commit.txt'));
    File(p.join(bundle.path, 'VERSION')).writeAsStringSync('2.0.0\n');
  });
  tearDown(() => bundle.deleteSync(recursive: true));

  test('the checked version follows the packaged release', () {
    marker.writeAsStringSync(revision);
    expect(
      verifyPortableBuild(bundle, revision, {
        'commit': revision,
        'version': '2.0.0',
      }),
      (revision: revision, version: '2.0.0'),
    );
    expect(
      () => verifyPortableBuild(bundle, revision, {
        'commit': revision,
        'version': '1.0.0',
      }),
      throwsStateError,
    );
  });

  test(
    'the packaged engine must agree with the launcher receipt and web build',
    () {
      marker.writeAsStringSync(revision);
      for (final (launcher, web) in [
        ('b' * 40, revision),
        (revision, 'b' * 40),
      ]) {
        expect(
          () => verifyPortableBuild(bundle, launcher, {
            'commit': web,
            'version': '2.0.0',
          }),
          throwsStateError,
        );
      }
    },
  );

  test(
    'an unstamped build may be checked without attributing it to a commit',
    () {
      expect(
        verifyPortableBuild(bundle, revision, {
          'commit': '',
          'version': '2.0.0',
        }),
        (revision: '', version: '2.0.0'),
      );
      expect(
        () => verifyPortableBuild(bundle, revision, {
          'commit': revision,
          'version': '2.0.0',
        }),
        throwsStateError,
      );
    },
  );
}
