// Lets the components run on the Dart VM. The tests replace these two.
void Function(String)? launchLink;
void Function(String, String)? saveFile;

Future<String> request(String path, String body) =>
    throw UnsupportedError('The dashboard needs a browser.');

void openGithub(String url) => launchLink?.call(url);
void download(String format, String content) => saveFile?.call(format, content);
void downloadBuild(String id) {}
({bool files, bool downloads})? browserCapabilities() => null;
Future<List<int>?> Function()? get webReportReader => null;
void clearPrivateLocation() {}
