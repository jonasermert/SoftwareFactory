import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:factory_windows/dashboard/dashboard.dart';
import 'package:factory_windows/dashboard/appearance/window_settings.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../quality/preview_test.dart' show fixture;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late Map<String, bool> flags;
  String? failure;
  setUp(() {
    failure = null;
    calls.clear();
    flags = {
      'startup': false,
      'pinned': false,
      'minimize': false,
      'tray': true,
    };
    messenger.setMockMethodCallHandler(WindowSettings.channel, (call) async {
      calls.add(call);
      if (call.method == failure)
        throw PlatformException(code: 'option_failed');
      if (flags.containsKey(call.method))
        flags[call.method] = call.arguments as bool;
      return Map<String, bool>.of(flags);
    });
  });
  tearDown(
    () => messenger.setMockMethodCallHandler(WindowSettings.channel, null),
  );

  Future<void> start(
    WidgetTester t, {
    bool desktop = true,
    GlobalKey? boundary,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1360, 860);
    addTearDown(t.view.reset);
    final data = jsonDecode(await fixture('snapshot', ''));
    data['projects'] = [
      ...data['projects'],
      for (var i = 1; i <= 65; i++) {'key': 'demo-$i', 'repository': 'demo/$i'},
    ];
    await t.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: FactoryApp(
          desktopSetup: desktop,
          transport: (_, _) async => jsonEncode(data),
        ),
      ),
    );
    await t.pumpAndSettle();
    if (desktop) {
      await t.tap(find.text('Window and start'));
      await t.pumpAndSettle();
    }
  }

  testWidgets('shared web dashboard does not request native settings', (
    t,
  ) async {
    await start(t, desktop: false);
    expect(find.text('Window and start'), findsNothing);
    expect(calls, isEmpty);
  });
  testWidgets('desktop preferences change only after explicit selection', (
    t,
  ) async {
    final folder = Platform.environment['FACTORY_PREVIEWS'];
    if (folder != null) {
      await t.runAsync(() async {
        for (final name in ['Geist', 'GeistMono', 'MaterialIcons']) {
          final path = name == 'MaterialIcons'
              ? 'fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/$name.ttf';
          await (FontLoader(name)..addFont(rootBundle.load(path))).load();
        }
      });
    }
    final key = GlobalKey();
    await start(t, boundary: key);
    expect(calls.single.method, 'state');
    expect(flags['startup'], isFalse);
    await t.tap(find.text('Minimize in the info area'));
    await t.pumpAndSettle();
    expect(flags['minimize'], isTrue);
    if (folder != null) {
      await t.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$folder/windows-settings.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
    for (final title in [
      'Always in the foreground',
      'Starting with Windows',
      'Starting with Windows',
      'Hide',
    ]) {
      await t.tap(find.text(title));
      await t.pumpAndSettle();
    }
    expect(flags['startup'], isFalse);
    expect(flags['pinned'], isTrue);
    expect(calls.map((c) => c.method), [
      'state',
      'minimize',
      'pinned',
      'startup',
      'startup',
      'hide',
    ]);
    expect(find.byType(WindowSettings), findsNothing);
  });
  testWidgets('missing tray does not allow hiding the window', (t) async {
    flags['tray'] = false;
    await start(t);
    expect(find.text('Hide'), findsNothing);
    await t.tap(find.text('Minimize in the info area'));
    await t.pumpAndSettle();
    expect(calls.single.method, 'state');
  });
  testWidgets('errors preserve the last confirmed state and allow retry', (
    t,
  ) async {
    failure = 'startup';
    await start(t);
    await t.tap(find.text('Starting with Windows'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('Windows could not accept the change.'),
      findsOneWidget,
    );
    expect(flags['startup'], isFalse);
    await t.tap(find.text('Reload'));
    await t.pumpAndSettle();
    expect(find.text('Reload'), findsNothing);
  });
}
