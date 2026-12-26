// Desktop host hooks.
void Function(String)? launchLink;
void Function(String, String)? saveFile;

Future<String> request(String path, String body) =>
    throw UnsupportedError('Please start the desktop host.');

void openGithub(String url) => launchLink?.call(url);
void download(String format, String content) => saveFile?.call(format, content);

void downloadBuild(String id) {}
void configureRouting() {}

// Native Flutter handles navigation without a browser default action.
void Function()? bindHistoryNavigation() => null;

({bool files, bool downloads})? browserCapabilities() => null;

Future<List<int>?> Function()? get webReportReader => null;

void clearPrivateLocation() {}
