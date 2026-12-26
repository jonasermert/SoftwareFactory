"""Optional persistence for the Notes starter."""
from .starter_routing import dependencies,install as routing,write


def install(root,plan):
    if "routing" not in plan["features"]:
        routing(root,plan)
    dependencies(root,"dependencies",{"shared_preferences":"^2.5.0"})
    write(root,{
        "lib/notes/preferences.dart":ADAPTER,
        "lib/notes/provider.dart":PROVIDER,
        "test/storage_test.dart":TEST.replace("APP_PACKAGE",plan["package"]),
    })
    with (root/"README.md").open("a",encoding="utf-8") as file:
        file.write("\nLocal storage is enabled. Shared preferences store one non-sensitive example note. "
                   "Do not use this sample for credentials or critical records.\n")


ADAPTER="""import 'package:shared_preferences/shared_preferences.dart';

import 'repository.dart';

class PreferencesNotes implements NotesRepository {
  static const key = 'factory.notes.v1';

  @override
  Future<String> read() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getString(key) ?? '';
  }

  @override
  Future<void> save(String text) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(key, text)) {
      throw StateError('Note was not saved');
    }
  }
}
"""

PROVIDER="""import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preferences.dart';
import 'repository.dart';

final notesProvider = Provider<NotesRepository>((ref) => PreferencesNotes());
"""

TEST="""import 'package:APP_PACKAGE/notes/preferences.dart';
import 'package:APP_PACKAGE/notes/repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('a second repository can reload a note', () async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesNotes().save('First');
    expect(await PreferencesNotes().read(), 'First');
    final memory = MemoryNotes();
    expect(await memory.read(), isEmpty);
  });
}
"""
