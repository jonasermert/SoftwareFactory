const releases = 'https://github.com/jonasermert/softwarefactory/releases';
final _version = RegExp(
  r'^(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})\.(0|[1-9][0-9]{0,8})(-rc\.(0|[1-9][0-9]{0,8}))?$',
);

String? releaseLink(String? version) =>
    version != null && _version.hasMatch(version)
    ? '$releases/tag/windows-v$version'
    : null;

bool allowedRelease(String url) =>
    url == releases ||
    url == releaseLink(url.split('/').last.replaceFirst('windows-v', ''));
bool allowedGithubLink(String url) =>
    allowedRelease(url) ||
    url == 'https://flutter.dev/flutterbench' ||
    url == 'https://flutter.dev/flutterbench/methodology' ||
    url == 'https://github.com/login/device' ||
    RegExp(
      r'^https://github\.com/jonasermert/softwarefactory/blob/main/docs/(?:(?:projects|automation|delivery)/)?[a-z0-9-]+\.md$',
    ).hasMatch(url) ||
    RegExp(
          r'^https://github\.com/[a-zA-Z0-9][a-zA-Z0-9_-]{0,38}/[\w.-]+/(?:(?:pull|issues)/\d+|actions/runs/\d+/attempts/\d+|commit/[a-f0-9]{40}|blob/(?:main|[a-f0-9]{40})/[\w./-]+#L\d+-L\d+)$',
        ).hasMatch(url) &&
        !url.split('/').contains('..');
