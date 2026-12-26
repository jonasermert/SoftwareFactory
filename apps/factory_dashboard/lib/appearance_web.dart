import 'package:web/web.dart' as web;

const _key = 'softwarefactory.appearance.v1';

String? read() => web.window.localStorage.getItem(_key);
void write(String value) => web.window.localStorage.setItem(_key, value);
