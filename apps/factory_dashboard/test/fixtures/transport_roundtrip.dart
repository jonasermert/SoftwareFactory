import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:factory_core/analytics_export.dart';
import 'package:factory_core/orders.dart';
import 'package:factory_dashboard/board/approval_response.dart';
import 'package:factory_dashboard/platform/browser_download.dart';
import 'package:factory_dashboard/platform/browser_transport.dart';
import 'package:factory_dashboard/platform/release_links.dart';
import 'package:web/web.dart' as web;

// Browser entry point compiled from Dart by the loopback integration suite.
// No server tokens, raw responses or account data are printed on failure.
Future<void> main() async {
  final marker = web.document.body!;
  var stage = 'login';
  void check(bool valid) {
    if (!valid) throw StateError(stage);
  }

  Future<Map> call(String path, [Map? data]) async {
    stage = path;
    return decodeUniqueJson(
      await request(path, data == null ? '' : jsonEncode(data)),
    ) as Map;
  }

  Future<void> unchanged() async {
    stage = 'conditional snapshot';
    check(await request('snapshot', '') == '');
  }

  try {
    final password = web.window.location.hash.substring(1);
    web.window.history.replaceState(null, '', '/');
    final credentials = {'name': 'tester', 'password': password};
    final login = await call('login', credentials);
    check(login['sid'] is int);
    check((await call('snapshot'))['tasks'].isEmpty);
    await unchanged();
    final created = (await call('tasks', {
      'project': 'softwarefactory',
      'title': 'Review',
    }))['tasks'].single;
    check(created['state'] == 'todo');
    await unchanged();
    final id = created['id'];
    final change = jsonEncode({'id': id, 'from': 'todo', 'state': 'doing'});

    // A concurrent writer sharing the cookie must not update this client's ETag.
    stage = 'external write';
    final other = await web.window
        .fetch(
          '/api/tasks'.toJS,
          web.RequestInit(
            method: 'POST',
            headers: web.Headers()..set('Content-Type', 'application/json'),
            body: change.toJS,
          ),
        )
        .toDart;
    check(other.status == 200);
    check(await request('tasks', change) == 'conflict');
    check((await call('snapshot'))['tasks'].single['state'] == 'doing');
    await unchanged();
    final card = (await call('tasks', {
      'id': id,
      'revision': 2,
      'patch': {'priority': 'high', 'description': '**Review**'},
    }))['tasks'].single;
    check(card['priority'] == 'high' && card['revision'] == 3);
    check(
      await request(
            'tasks',
            jsonEncode({'id': id, 'revision': 2, 'comment': 'stale'}),
          ) ==
          'conflict',
    );
    final notes = (await call('tasks', {
      'id': id,
      'revision': 3,
      'comment': 'Mobile verified',
    }))['tasks'].single['events'];
    check(notes.length == 4 && notes.first['message'] == 'Mobile verified');
    check(
      (await call('github', {'project': 'softwarefactory'}))['status'] ==
          'disabled',
    );
    check((await call('monitor', {'action': 'status'}))['rows'].isEmpty);
    final overview = await call('overview', {'action': 'status'});
    check(
      overview['tools'] == false &&
          (overview['rows'] as List).any((row) => row['key'] == 'demomeals'),
    );
    await unchanged();
    stage = 'analytics';
    final analytics = decodeAnalyticsPayload(
      await request(
        'analytics',
        jsonEncode({'unit': 'day', 'project': 'softwarefactory'}),
      ),
      unit: 'day',
      project: 'softwarefactory',
    );
    check(
      analytics['report']['timeline'].length == 14 &&
          analytics['report']['total']['runs'] == 1 &&
          analytics['report']['total']['averageSeconds'] == 2,
    );
    final exported = Completer<void>();
    final csv = web.HTMLButtonElement()
      ..id = 'csv'
      ..textContent = 'CSV';
    csv.onclick = ((web.Event _) {
      download('csv', analytics['csv']);
      csv.remove();
      exported.complete();
    }).toJS;
    marker.append(csv);
    await exported.future.timeout(const Duration(seconds: 15));
    await unchanged();
    check(
      (await call('knowledge', {
            'project': 'softwarefactory',
            'query': 'test',
            'mode': 'hybrid',
          }))['status'] ==
          'disabled',
    );
    await unchanged();
    check((await call('pilots', {'action': 'list'}))['projects'].isEmpty);
    await unchanged();
    // Exercise the same verifier used by the order dialog against live Shelf
    // responses. Neither a stale preview nor a read may add a new version.
    final order = {'task': id, 'project': 'softwarefactory', 'revision': 4};
    final saved = <String>[];
    for (final version in [1, 2]) {
      final draft = {
        ...order,
        'fields': {
          'issue': '82',
          'goal': 'Änderung 👋',
          'scope': 'Board',
          'criteria': 'Testable',
          'tests': version == 1 ? 'Widget' : 'Widget and browser',
          'limits': 'Local',
        },
      };
      final preview = await call('overview', {
        ...draft,
        'action': 'orderPreview',
      });
      final doc = verifyOrder(preview['document']);
      check(doc['version'] == version && preview['errors'].isEmpty);
      final export = {...draft, 'action': 'orderExport'};
      final stale = await call('overview', {...export, 'preview': '0' * 64});
      check(stale['error'] != null && !stale.containsKey('document'));
      await unchanged();
      final response = await call('overview', {
        ...export,
        'preview': doc['sha256'],
      });
      final receipt = verifyOrder(response['document']);
      check(receipt['sha256'] == doc['sha256']);
      saved.add(receipt['sha256']);
      final updated = (await call('snapshot'))['tasks'].single;
      check(updated['order']['version'] == version && updated['revision'] == 4);
      await unchanged();
    }
    for (final version in [1, 2]) {
      final read = await call('overview', {
        ...order,
        'action': 'orderRead',
        'version': version,
      });
      final doc = verifyOrder(read['document']);
      check(
        doc['sha256'] == saved[version - 1] &&
            doc['version'] == version &&
            read['plan']['order']['sha256'] == doc['sha256'] &&
            read['plan']['approved'] == false,
      );
    }
    await unchanged();
    stage = 'link policy';
    const repository = 'https://github.com/jonasermert/softwarefactory';
    check(!allowedGithubLink('https://example.org/'));
    check(allowedGithubLink('$repository/pull/31'));
    check(
      allowedGithubLink(
        '$repository/blob/${'a' * 40}/scripts/evidence.py#L30-L33',
      ),
    );
    check(!allowedGithubLink('$repository/blob/${'a' * 40}/../hidden#L30-L33'));
    check((await call('account', {'action': 'logout'}))['signedOut'] == true);
    check((await call('snapshot'))['error'] == 'login');
    final next = await call('login', credentials);
    check(next['sid'] != login['sid']);
    // The test server holds this authenticated response through a full
    // logout and new login. No old payload may repopulate the session cache.
    final previous = request(
      'snapshot',
      '',
    ).then((_) => false, onError: (Object error) => error is StateError);
    check((await call('account', {'action': 'logout'}))['signedOut'] == true);
    final current = await call('login', credentials);
    check(current['sid'] != next['sid']);
    await call('monitor', {'action': 'status'});
    stage = 'previous session response discarded';
    check(await previous);
    check((await call('snapshot'))['user']['sid'] == current['sid']);
    await unchanged();

    // Both identities and both versions only exist on the disposable board.
    // No dispatch, provider or release operation is involved.
    Future<Map> entry(String name) async {
      final response = await call('overview', {'action': 'approvals'});
      stage = 'approval queue';
      final item = approvalItems(response, account: name).single;
      check(item['document']['sha256'] == saved.last);
      return item;
    }

    final own = await entry('tester');
    check(own['author'] == 'tester' && own['canDecide'] == false);
    await call('account', {
      'action': 'create',
      'name': 'reviewer',
      'role': 'operator',
      'projects': ['softwarefactory'],
      'enabled': true,
      'password': password,
    });
    await call('account', {'action': 'logout'});
    await call('login', {'name': 'reviewer', 'password': password});
    for (final step in ['spec', 'review']) {
      final item = await entry('reviewer');
      check(item['stage'] == step && item['canDecide'] == true);
      final decision = {
        'action': 'decide',
        'project': 'softwarefactory',
        'task': id,
        'stage': step,
        'token': item['token'],
        'verdict': 'approve',
        'reason': step == 'spec' ? ' ' : 'Compare both exports',
        'evidence': '',
      };
      final rejected = await request('overview', jsonEncode(decision)).then(
        (_) => false,
        onError: (Object error) =>
            error is StateError &&
            error.message == 'Factory request failed (400)',
      );
      check(rejected);
      final receipt = await call('overview', {
        ...decision,
        'reason': 'Fixture revisions checked',
        'evidence': step == 'review' ? 'Both hashes matched' : '',
      });
      check(receipt['saved'] == true);
    }
    final completed = await entry('reviewer');
    check(completed['status'] == 'approve' && completed['canDecide'] == false);
    check(
      completed['history'].length == 2 &&
          completed['history'].first['evidence'] == 'Both hashes matched',
    );
    await call('account', {'action': 'logout'});
    marker.setAttribute('data-result', 'passed');
  } catch (error) {
    marker.setAttribute(
      'data-result',
      'failed at $stage (${error.runtimeType})',
    );
  }
}
