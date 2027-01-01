part of '../fresh_profile.dart';

/// Create a real, project-scoped viewer using the admin form. Everything,
/// including both credentials, belongs to the disposable browser rehearsal.
Future<void> _viewer(
  Page page,
  String origin, {
  bool checkViews = false,
}) async {
  const name = 'web-user';
  const project = 'softwarefactory';
  final random = Random.secure();
  final password = base64Url.encode(
    List.generate(32, (_) => random.nextInt(256)),
  );
  Future<void> click(String label) => _button(page, label).click();
  Locator check(String label) =>
      page.getByRole('checkbox', name: label, exact: true);
  Future<void> see(String text) => page
      .locator('[aria-label*="$text"]')
      .or(page.getByText(text))
      .filter(visible: true)
      .first
      .waitFor();
  await _reload(page);
  await click('Tasks');
  if (checkViews) {
    await see('Milestone completed.');
    await page.locator(dropdown('★ First sprint')).waitFor();
  } else {
    await click('Managing views');
    await _field(page, 'View name', 'Private admin view');
    await _taskReply(page, _button(page, 'Newly save'), 'saveView');
    final pinned = await _taskReply(
      page,
      _button(page, 'As a start view'),
      'defaultView',
    );
    if (pinned['views'].single['startup'] != true)
      throw StateError('Admin start view missing');
    await _button(page, 'Remove start view').waitFor();
  }
  final accountButton = page.getByRole('button', name: 'My account');
  await accountButton.click();
  await createScopedViewer(page, origin, name, password);
  final signedOut = await _accountReply(
    page,
    origin,
    'logout',
    _button(page, 'Sign out').last,
  );
  if (signedOut['signedOut'] != true) throw StateError('Sign out rejected');
  await _button(page, 'Open dashboard').waitFor();
  if (await page.locator('form input[type="password"]').count() != 0) {
    throw StateError('Saved form after account switch');
  }
  await _field(page, 'Username', name);
  await _field(page, 'Password', password);
  final (reply, _) = await (
    page.waitForResponse(
      predicate: (r) => r.url() == '$origin/api/snapshot' && r.status() == 200,
    ),
    click('Open dashboard'),
  ).wait;
  final data = await reply.json();
  if (data['user']['role'] != 'viewer' ||
      data['user']['name'] != name ||
      data['projects'].single['key'] != project ||
      (data['views'] as List).isNotEmpty ||
      (data['milestones'] as List).any((m) => m['project'] != project)) {
    throw StateError('Unexpected viewer snapshot');
  }
  Future<void> hidden(List<String> labels) async {
    for (final label in labels) {
      if (await _button(page, label).count() != 0) {
        throw StateError('Privileged action visible to viewer: $label');
      }
    }
  }

  await _button(page, 'Tasks').waitFor();
  await hidden(['Terminal', 'Backups', 'Acceptance', 'Check setup']);
  await click('Projects');
  await check('Repositories').waitFor();
  for (final section in [
    'Monitoring',
    'Packages',
    'Security',
    'Releases',
    'Backups',
    'Acceptance',
  ]) {
    if (await page.locator('[aria-label="$section"]').count() != 0 ||
        await check(section).count() != 0) {
      throw StateError('Privileged project section visible: $section');
    }
  }
  await click('Tasks');
  await page.locator(dropdown('Standard view')).waitFor();
  await see('Sprint Two · softwarefactory');
  for (final name in ['★ Private admin view', '★ First sprint']) {
    if (await page.getByRole('option', name: name).count() != 0) {
      throw StateError('View of another account visible: $name');
    }
  }
  await hidden([
    'New task',
    'New milestone',
    'Edit',
    'Check completion',
    'Archiving',
  ]);
  for (final key in [project, 'demobooks']) {
    final response = await page.request.post(
      '$origin/api/tasks',
      headers: {
        'origin': origin,
        'content-type': 'application/json',
        'X-Factory-Session': data['user']['sid'].toString(),
      },
      data: {
        'action': 'saveMilestone',
        'project': key,
        'goal': 'Test',
        'start': '2028-04-01',
        'end': '2028-04-01',
        'cards': [],
        'milestone': null,
        'token': null,
      },
    );
    if (response.status() != 403)
      throw StateError('Viewer milestone authorization failed');
  }
  if (checkViews) await _personalView(page);
  final listing = await _accountReply(page, origin, 'list', accountButton);
  await check('Profile').waitFor();
  if (listing.containsKey('users') ||
      listing.containsKey('audit') ||
      await check('User').count() != 0 ||
      await check('Audit-Log').count() != 0) {
    throw StateError('Viewer saw administrative account data');
  }
  await _accountReply(page, origin, 'logout', _button(page, 'Sign out').last);
  await _button(page, 'Open dashboard').waitFor();
}

Future<Map> _accountReply(
  Page page,
  String origin,
  String action,
  Locator control, {
  int status = 200,
}) async {
  final (reply, _) = await (
    page.waitForResponse(
      predicate: (r) =>
          r.url() == '$origin/api/account' &&
          r.request().postDataJSON()['action'] == action,
    ),
    control.click(),
  ).wait;
  if (reply.status() != status) throw StateError('Account $action failed');
  return await reply.json() as Map;
}

/// Use the actual controls and verify the saved project scope.
/// Both browser checks call this on a disposable board at 1360 x 850.
Future<void> createScopedViewer(
  Page page,
  String origin,
  String name,
  String password,
) async {
  const project = 'softwarefactory';
  Future<void> click(String label) => _button(page, label).click();
  Locator check(String label) =>
      page.getByRole('checkbox', name: label, exact: true);
  Future<void> see(String text) => page
      .locator('[aria-label*="$text"]')
      .or(page.getByText(text))
      .filter(visible: true)
      .first
      .waitFor();
  const originalDisplay =
      'admin'; // Both ephemeral profiles use this bootstrap name.
  Future<void> changeName(String next) async {
    await click('Change the display name');
    await _field(page, 'Display name', next, previous: originalDisplay);
  }

  await changeName('Unsaved name');
  await page.route(
    '$origin/api/account',
    (route) => route.fulfill(status: 400, json: {'error': 'Profile rejected'}),
    times: 1,
  );
  await _accountReply(
    page,
    origin,
    'profile',
    _button(page, 'Save'),
    status: 400,
  );
  await page
      .getByRole('alert')
      .filter(hasText: RegExp('Amendment rejected'))
      .waitFor();
  if (await page.locator('[aria-label*="Unsaved name"]').count() != 0) {
    throw StateError('Rejected profile was published');
  }
  await changeName('Admin Web');
  final profile = await _accountReply(
    page,
    origin,
    'profile',
    _button(page, 'Save'),
  );
  if (profile['user']['display'] != 'Admin Web')
    throw StateError('Profile change lost');
  await see('Admin Web');
  await check('User').click();
  await click('Create Users');
  await _field(page, 'Username', name);
  await page.locator(dropdown('Viewer')).waitFor();
  await check(project).click();
  await page
      .getByRole('checkbox', name: project, exact: true, checked: true)
      .waitFor();
  // Offscreen fields can exist long before a field is tappable.
  // Wait for the bottom field to enter the visible part of the dialog.
  await page.mouse.move(670, 425);
  await revealControl(() async {
    final box = await page
        .getByRole('textbox', name: 'Repeat the password', exact: true)
        .boundingBox();
    return box != null && box.y > 0 && box.y + box.height < 760;
  }, () => page.mouse.wheel(0, 800));
  await _field(page, 'New password', password);
  await _field(page, 'Repeat the password', password);
  final users = await _accountReply(
    page,
    origin,
    'create',
    _button(page, 'Save'),
  );
  final created = (users['users'] as List).whereType<Map>().singleWhere(
    (u) => u['name'] == name,
  );
  if (created['role'] != 'viewer' ||
      created['enabled'] != true ||
      created['projects'].single != project ||
      created.containsKey('password')) {
    throw StateError('Wrong viewer scope');
  }
  await see('@$name');
  await check('Profile').click();
  await _button(page, 'Change the display name').waitFor();
}

/// The restricted account owns its filters even though it cannot edit tasks.
Future<void> _personalView(Page page) async {
  Locator button(String label) => _button(page, label);
  Future<void> click(String label) => button(label).click();
  Future<Map> submit(String label, String action) =>
      _taskReply(page, button(label), action);
  Locator shown(String option) => page.locator(dropdown(option));
  Future<void> choose(String label, String item) async {
    await page.locator(dropdown(label)).selectOption(item);
  }

  Future<void> narrowBoard() async {
    await page.mouse.move(165, 425);
    await revealControl(
      () => shown('All priorities').isVisible(),
      () => page.mouse.wheel(0, 130),
    );
  }

  Future<void> filtered() async {
    await _checkBoardWidth(page);
    await shown('★ My blockades').waitFor();
    await shown('Duration date').waitFor();
    await shown('Critical').waitFor();
    await page.getByRole('checkbox', name: 'Blocked', checked: true).waitFor();
    await page
        .getByText('No tasks for this view.')
        .or(page.locator('[aria-label*="No tasks for this view."]'))
        .first
        .waitFor();
    if (await page.getByRole('group', name: RegExp(r'^Task #')).count() != 0) {
      throw StateError('Unexpected tasks in the empty view');
    }
  }

  void verify(Map response, String name, bool pinned) {
    final row = response['views'].single;
    final filters = row['filters'];
    if (row['name'] != name ||
        row['startup'] != pinned ||
        filters['priority'] != 'critical' ||
        filters['sort'] != 'due' ||
        filters['blocked'] != true) {
      throw StateError('Incorrect saved viewer filters');
    }
  }

  await page.setViewportSize(390, 844);
  await page.getByRole('button', name: 'Tasks', exact: true).waitFor();
  await choose('Latest first', 'Duration date');
  await narrowBoard();
  await choose('All priorities', 'Critical');
  await page.getByRole('checkbox', name: 'Blocked', exact: true).click();
  await click('Managing views');
  await _field(page, 'View name', 'My blockades');
  final saved = await submit('Newly save', 'saveView');
  verify(saved, 'My blockades', false);
  final id = saved['views'].single['id'];
  // The HTTP response arrives before the page replaces its active view.
  await shown('My blockades').waitFor();
  final pin = page.getByRole(
    'button',
    name: 'As a start view',
    exact: true,
    disabled: false,
  );
  await pin.waitFor();
  final pinned = await _taskReply(page, pin, 'defaultView', keyboard: true);
  verify(pinned, 'My blockades', true);
  await button('Remove start view').waitFor();
  await click('Managing views');
  await filtered();

  await page.reload(waitUntil: WaitUntilState.domcontentloaded);
  final opened = await _taskReply(
    page,
    page.getByRole('button', name: 'Tasks', exact: true),
    'openView',
  );
  verify(opened, 'My blockades', true);
  await filtered();
  await page.setViewportSize(1360, 850);
  await button('Tasks').waitFor();
  await click('Managing views');
  await _field(page, 'View name', 'Current', previous: 'My blockades');
  final renamed = await submit('Save changes', 'saveView');
  verify(renamed, 'Current', true);
  if (renamed['views'].single['id'] != id)
    throw StateError('View identity changed');
  await shown('★ Current').waitFor();
  await click('Reset');
  await shown('Latest first').waitFor();
  final selected = await _taskReply(
    page,
    shown('Standard view'),
    'openView',
    option: '★ Current',
  );
  verify(selected, 'Current', true);
  await shown('★ Current').waitFor();
  // Opening a view replaces the controls with a progress indicator.
  await click('Managing views');
  await click('Delete view');
  final deleted = await submit('Delete', 'deleteView');
  if ((deleted['views'] as List).isNotEmpty)
    throw StateError('Deleted viewer filter survived');
  await shown('Standard view').waitFor();
}
