import 'dart:async';
import 'dart:js_interop';

import 'package:factory_core/layers.dart';
import 'package:web/web.dart' as web;

void main() {
  final document = web.document;
  final model = LayerEditor(DateTime.now());
  final grid = document.querySelector('#grid') as web.HTMLTableElement;
  final status = document.querySelector('#message')!;
  void update() {
    status.textContent = '${model.count} Permitted directions';
  }

  void heading(web.HTMLTableRowElement row, String title, String scope) {
    final el = document.createElement('th')
      ..textContent = title
      ..setAttribute('scope', scope);
    row.appendChild(el);
  }

  void render() {
    final names = model.names;
    grid.textContent = '';
    final top = grid.insertRow();
    heading(top, 'From ↓ / After →', 'col');
    for (final name in names) {
      heading(top, name, 'col');
    }
    for (final from in names) {
      final row = grid.insertRow();
      heading(row, from, 'row');
      for (final to in names) {
        final box = web.HTMLInputElement()
          ..type = 'checkbox'
          ..setAttribute('aria-label', '$from → $to')
          ..checked = model.permits(from, to);
        box.onchange = ((web.Event event) {
          model.change(from, to, box.checked);
          update();
        }).toJS;
        row.insertCell().appendChild(box);
      }
    }
    update();
  }

  document.querySelector('#reset')!.onClick.listen((_) {
    model.reset();
    render();
  });
  final input = document.querySelector('#file') as web.HTMLInputElement;
  var generation = 0;
  input.onChange.listen((_) async {
    final version = ++generation;
    try {
      final file = input.files?.item(0);
      if (file == null || file.size > 1000000) throw const FormatException();
      final raw = (await file.text().toDart).toDart;
      if (generation != version) return;
      model.load(raw);
      render();
    } catch (_) {
      if (generation == version)
        status.textContent = 'File invalid. Previous rules are maintained.';
    }
  });
  document.querySelector('#save')!.onClick.listen((_) {
    final blob = web.Blob(
      [model.save().toJS].toJS,
      web.BlobPropertyBag(type: 'application/json'),
    );
    final url = web.URL.createObjectURL(blob);
    web.HTMLAnchorElement()
      ..href = url
      ..download = 'rules.json'
      ..click();
    Timer(const Duration(seconds: 1), () => web.URL.revokeObjectURL(url));
  });
  render();
}
