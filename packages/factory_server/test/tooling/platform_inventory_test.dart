import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:factory_server/factory_server.dart';
import 'package:test/test.dart';

void main() {
  late Directory temp;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('platform sample ');
    addTearDown(() => temp.delete(recursive: true));
  });
  File create(String name) =>
      File('${temp.path}/$name')..createSync(recursive: true);
  test('archive filters signing details, reads XML and binary plists and detects extension drift', () async {
    create('Info.plist')
        .writeAsStringSync('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>ApplicationProperties</key><dict>
<key>CFBundleVersion</key><string>5</string>
<key>CFBundleIdentifier</key><string>de.ä</string>
<key>SigningIdentity</key><string>private</string>
</dict></dict></plist>''');
    create('Products/Main.app/Contents/Info.plist').writeAsBytesSync(
      base64Decode(
        'YnBsaXN0MDDRAQJfEA9DRkJ1bmRsZVZlcnNpb25RNQgLHQAAAAAAAAEBAAAAAAAAAAMAAAAAAAAAAAAAAAAAAAAf',
      ),
    );
    create('Products/Main.app/PlugIns/Widget.appex/Info.plist')
        .writeAsBytesSync(
          base64Decode(
            'YnBsaXN0MDDRAQJfEA9DRkJ1bmRsZVZlcnNpb25RNAgLHQAAAAAAAAEBAAAAAAAAAAMAAAAAAAAAAAAAAAAAAAAf',
          ),
        );
    if (!Platform.isWindows)
      Link('${temp.path}/Products/Alias.app').createSync('Main.app');
    final data = await platformInventory(['xcarchive', temp.path]);
    expect(data['metadata'], {
      'CFBundleIdentifier': 'de.ä',
      'CFBundleVersion': '5',
    });
    expect(data['targets'], ['Main.app', 'Widget.appex']);
    expect(data['versionIssues'], ['Widget.appex']);
  });
  test('Gradle configurations, platform availability and explicit bundletool trust', () async {
    create('app/build.gradle.kts');
    create('gradlew');
    create('local.properties');
    final data = await platformInventory(['android', temp.path]);
    expect(data, {
      'configs': ['app/build.gradle.kts', 'gradlew'],
      'modules': ['app'],
    });
    if (!Platform.isMacOS)
      expect(
        (await platformInventory(['xcode']))['requires'],
        'macOS with Xcode',
      );
    await expectLater(
      platformInventory(['bundle', 'tool.jar', 'app.aab']),
      throwsFormatException,
    );
    await expectLater(
      validateAndroidBundle('tool.jar', 'app.aab', trusted: false),
      throwsA(isA<Denied>()),
    );
  });
  group('Android APK', () {
    late File apk, tool;
    late Map<String, String> evidence;
    setUp(() {
      apk = create('example app.apk')..writeAsStringSync('fixture');
      tool = create('apkanalyzer');
      final sha = sha256.convert(apk.readAsBytesSync()).toString();
      evidence = {
        for (final key in ['variants', 'manifest', 'install', 'sha256'])
          key: sha,
      };
    });
    Future<String> probe(List<String> args) async {
      expect(args, [
        tool.resolveSymbolicLinksSync(),
        'manifest',
        'application-id',
        apk.resolveSymbolicLinksSync(),
      ]);
      return 'org.demo\n';
    }

    Future<RowData> inspect([String id = 'org.demo']) => inspectAndroidApk(
      apk,
      tool,
      id,
      evidence,
      trusted: true,
      invoke: probe,
    );
    test('identity and all four independent digests must match', () async {
      expect((await inspect())['passed'], isTrue);
      final wrong = await inspect('org.wrong');
      expect(wrong['passed'], isFalse);
      expect(wrong['identityMatches'], isFalse);
      expect(wrong['invalid'], isEmpty);
      evidence.remove('install');
      expect((await inspect())['invalid'], ['install']);
      apk.writeAsStringSync('changed');
      expect((await inspect())['invalid'], [
        'variants',
        'manifest',
        'install',
        'sha256',
      ]);
    });
    test('reject replacement during manifest inspection', () async {
      await expectLater(
        inspectAndroidApk(
          apk,
          tool,
          'org.demo',
          evidence,
          trusted: true,
          invoke: (args) async {
            apk.writeAsStringSync('replacement');
            return 'org.demo';
          },
        ),
        throwsA(isA<Denied>()),
      );
    });
    test(
      'refuse invalid IDs, extensions and missing trust before invoking a tool',
      () async {
        Future<String> never(List<String> args) async =>
            fail('must not launch');
        for (final (source, id, trust) in [
          (apk, 'org.demo', false),
          (apk, 'demo', true),
          (apk, 'org.d-e', true),
          (apk, 'org.1demo', true),
          (create('app.apk.zip'), 'org.demo', true),
        ]) {
          await expectLater(
            inspectAndroidApk(
              source,
              tool,
              id,
              evidence,
              trusted: trust,
              invoke: never,
            ),
            throwsA(isA<Denied>()),
          );
        }
        if (!Platform.isWindows) {
          final alias = Link('${temp.path}/link.apk')..createSync(apk.path);
          await expectLater(
            inspectAndroidApk(
              File(alias.path),
              tool,
              'org.demo',
              evidence,
              trusted: true,
              invoke: never,
            ),
            throwsA(isA<Denied>()),
          );
        }
      },
    );
  });
}
