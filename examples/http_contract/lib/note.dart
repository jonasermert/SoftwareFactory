import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';

enum Status { draft, ready, unknown }

class Note {
  const Note(this.title, this.rawStatus, [this.tag]);
  final String title;
  final String rawStatus;
  final String? tag;

  Status get status => Status.values.firstWhere(
        (item) => item.name == rawStatus,
        orElse: () => Status.unknown,
      );

  factory Note.fromJson(Map<String, dynamic> json) {
    final title = json['title'], status = json['status'], tag = json['tag'];
    if (title is! String ||
        status is! String ||
        tag != null && tag is! String) {
      throw const FormatException('Unsupported note contract');
    }
    return Note(title, status, tag as String?);
  }

  Map<String, Object?> toJson() => {
        'title': title,
        'status': rawStatus,
        if (tag != null) 'tag': tag,
      };
}

abstract interface class Notes {
  Future<Note> read();
}

class MemoryNotes implements Notes {
  const MemoryNotes(this.note);
  final Note note;
  @override
  Future<Note> read() async => note;
}

class InvalidNote implements Exception {
  const InvalidNote();
}

class LocalNotes implements Notes {
  LocalNotes(this.port);
  final int port;
  @override
  Future<Note> read() async {
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        final request =
            await client.getUrl(Uri.http('127.0.0.1:$port', '/note'));
        request.followRedirects = false;
        final response = await request.close();
        final text = await utf8.decoder.bind(response).join();
        if (response.statusCode == 503 && attempt == 0) continue;
        if (response.statusCode == 422) throw const InvalidNote();
        if (response.statusCode != 200)
          throw const HttpException('Unavailable');
        return Note.fromJson(jsonDecode(text) as Map<String, dynamic>);
      }
      throw const HttpException('Retry limit');
    } finally {
      client.close(force: true);
    }
  }
}

class NoteView extends StatelessWidget {
  const NoteView(this.note, {super.key});
  final Future<Note> note;
  @override
  Widget build(BuildContext context) => FutureBuilder<Note>(
        future: note,
        builder: (_, state) {
          if (state.error is InvalidNote) return const Text('Invalid note');
          if (state.hasError) return const Text('Not available');
          if (!state.hasData) return const Text('Load');
          return Text(state.requireData.title);
        },
      );
}
