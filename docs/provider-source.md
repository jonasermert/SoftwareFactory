# Provider-Graph in Phase 228

Under Architecture and Features in Web and Windows Use your own data.

```json
{"source":{"files":{"lib/view.dart":"final cards = Provider((ref) { final c = StreamController<int>(); return ref.watch(items); });"},"analyzer":[]}}
```

The graph shows the target names of watch, read and lists per provider. The list leaks includes StreamController, AnimationController and TextEditingController without visible onDispose-Call for proposals. Support is provided for direct method references and arrow functions. The reader captures simple final or var declarations and does not replace dart type resolution. Generated code, indirect cleanup functions and complex literals require manual testing.

Under analyzer, if necessary, suitable, prefiltered diagnoses as a list with file and line. The output separates common hits and deviations. Without analyzer import, only the local hits are meaningful.
