part of '../fresh_profile.dart';

Locator _button(Page page, String name) =>
    page.getByRole('button', name: name, exact: true);

Future<void> _field(
  Page page,
  String name,
  String value, {
  String? previous,
}) async {
  await page.getByRole('textbox', name: name, exact: true).click();
  final input = page.locator(
    'input[aria-label="$name"]:focus,textarea[aria-label="$name"]:focus',
  );
  await input.waitFor(state: WaitForSelectorState.attached);
  // WebKit can attach an empty editor before Flutter seeds its saved value.
  if (previous != null) {
    final deadline = Stopwatch()..start();
    while (await input.inputValue() != previous) {
      if (deadline.elapsed > const Duration(seconds: 5)) {
        throw StateError('Expected the saved field value');
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
  await fillEditor(value, input.fill, input.inputValue);
}

Future<Map> _taskReply(
  Page page,
  Locator control,
  String? action, {
  String? step,
  bool keyboard = false,
}) async {
  late Response reply;
  try {
    (reply, _) = await (
      page.waitForResponse(
        predicate: (r) {
          if (Uri.parse(r.url()).path != '/api/tasks') return false;
          final data = r.request().postDataJSON();
          return data is Map && data['action'] == action;
        },
      ),
      keyboard ? control.press('Enter') : control.click(),
    ).wait;
  } on ParallelWaitError catch (error) {
    // Surface the failed step without logging response or form contents.
    throw StateError(
      'Task ${step ?? action} did not complete (${error.runtimeType})',
    );
  }
  if (reply.status() != 200) {
    throw StateError('Unexpected $action response (${reply.status()})');
  }
  return await reply.json() as Map;
}

Future<void> _reloadFlutter(Page page) async {
  await page.reload(waitUntil: WaitUntilState.domcontentloaded);
  final semantics = page.locator('flt-semantics-placeholder');
  await semantics.waitFor(state: WaitForSelectorState.attached);
  await semantics.dispatchEvent('click');
  await _button(page, 'Tasks').waitFor();
}

Future<void> _planning(Page page, {bool keepClosed = false}) async {
  const title = 'Probe · Reading the setup check';
  Locator button(String label) => _button(page, label);
  Future<void> click(String label) => button(label).click();
  Future<Map> submit(String label, String action) =>
      _taskReply(page, button(label), action);
  Future<void> choose(String label, String item) async {
    await click(label);
    final option = page.getByRole('menuitem', name: item, exact: true);
    await option.click();
    await option.waitFor(state: WaitForSelectorState.detached);
  }

  Future<void> see(String text) => page
      .locator('[aria-label*="$text"]')
      .or(page.getByText(text))
      .first
      .waitFor();
  Map card(Map data) => (data['tasks'] as List).whereType<Map>().singleWhere(
    (r) => r['title'] == title,
  );
  Map sprint(Map data, String name) => (data['milestones'] as List)
      .whereType<Map>()
      .singleWhere((r) => r['goal'] == name);

  await click('Tasks');
  for (final (goal, date) in [
    ('Sprint One', '2028-02-29'),
    ('Sprint Two', '2028-03-01'),
  ]) {
    await click('New milestone');
    await _field(page, 'Delivery target', goal);
    await _field(page, 'Starting date · JJJJ-MM-TT', date);
    if (goal == 'Sprint One') {
      await _field(page, 'End date · JJJJ-MM-TT', '2028-02-28');
      await page
          .getByRole('alert', name: 'Check period', exact: true)
          .waitFor();
      await page
          .getByRole('button', name: 'Save planning', disabled: true)
          .waitFor();
      await page.getByRole('checkbox', name: title).click();
    }
    await _field(
      page,
      'End date · JJJJ-MM-TT',
      date,
      previous: goal == 'Sprint One' ? '2028-02-28' : null,
    );
    await page
        .getByRole('alert', name: 'Check period', exact: true)
        .waitFor(state: WaitForSelectorState.detached);
    final data = await submit('Save planning', 'saveMilestone');
    final plan = sprint(data, goal);
    if (plan['start'] != date ||
        plan['end'] != date ||
        plan['project'] != 'softwarefactory' ||
        plan['total'] != (goal == 'Sprint One' ? 1 : 0) ||
        sprint(data, 'Sprint One')['pending'].single != card(data)['id']) {
      throw StateError('Unexpected $goal planning snapshot');
    }
    await see('$goal · softwarefactory');
  }
  await choose('All cards', 'Sprint One · softwarefactory #1');
  await see('0 of 1 done');
  await click('Managing views');
  await _field(page, 'View name', 'First sprint');
  final saved = await submit('Newly save', 'saveView');
  if (saved['views'].single['filters']['milestone'] !=
      sprint(saved, 'Sprint One')['id'].toString()) {
    throw StateError('Wrong milestone filter');
  }
  final pinned = await submit('As a start view', 'defaultView');
  if (pinned['views'].single['startup'] != true) {
    throw StateError('Could not set startup view');
  }
  await button('Remove start view').waitFor();
  await click('Managing views');
  await click('Check completion');
  await see('1 Transferring open cards');
  final dialog = page.getByRole('alertdialog');
  await dialog
      .locator('[aria-label*="$title"]')
      .or(dialog.getByText(title))
      .first
      .waitFor();
  await click('Cancel');
  await button(title).waitFor();
  await click('Check completion');
  await choose('Back to the backlog', 'Sprint Two · 2028-03-01 #2');
  final closed = await submit('Confirm closeout', 'closeMilestone');
  final dest = sprint(closed, 'Sprint Two');
  if (sprint(closed, 'Sprint One')['closed'] != true ||
      dest['pending'].single != card(closed)['id'] ||
      card(closed)['milestone'] != dest['id']) {
    throw StateError('Open task not transferred');
  }
  Future<void> unavailable(Map data) async {
    final view = data['views'].single;
    if (view['reason'] != 'closed' || view['filters'] != null) {
      throw StateError('Closed view leaked its filters');
    }
    await see('Milestone completed.');
    await button('★ First sprint').waitFor();
    if (await button(title).count() != 0 ||
        await button('Check completion').count() != 0 ||
        await button('New task').count() != 0) {
      throw StateError('Closed view unexpectedly exposed the board');
    }
  }

  await unavailable(closed);
  await _reloadFlutter(page);
  await unavailable(await submit('Tasks', 'openView'));
  if (keepClosed) {
    await click('Overview');
    return;
  }
  await click('Managing views');
  await click('Delete view');
  final cleared = await submit('Delete', 'deleteView');
  if ((cleared['views'] as List).isNotEmpty) {
    throw StateError('Stale startup view after deletion');
  }
  await button('Standard view').waitFor();
  await choose('All cards', 'Sprint Two · softwarefactory #2');
  await see('0 of 1 done');
  await button(title).waitFor();
  await click('Overview');
  await see('Sprint Two · softwarefactory');
}
