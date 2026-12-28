part of '../fresh_profile.dart';

/// Use the actual Flutter semantics tree and Shelf snapshot. The profile is
/// disposable and contains two demonstration cards on entry.
Future<void> _mobileTasks(Page page) async {
  const title = 'Web test';
  const markdown = '**Important**';
  var checklistTitle = 'Mobil';
  Locator role(String role, String label) =>
      page.getByRole(role, name: label, exact: true);
  Locator button(String label) => role('button', label);
  Future<void> fill(String label, String value) async {
    await role('textbox', label).tap();
    final editor = page.locator(
      'input[aria-label="$label"]:focus,textarea[aria-label="$label"]:focus',
    );
    await editor.waitFor(state: WaitForSelectorState.attached);
    if (label == 'Search cards') {
      // The board can rebuild and move focus while filtering. Inspect the
      // named input even after focus moves, then check the resulting cards.
      final search = role('textbox', label);
      await fillEditor(value, search.fill, search.inputValue);
      for (final demo in [
        'Probe · Reading the setup check',
        'Probe · Flutter-Tests planen',
      ]) {
        await button(demo).waitFor(state: WaitForSelectorState.detached);
      }
    } else {
      await fillEditor(value, editor.fill, editor.inputValue);
    }
  }

  Future<void> reveal(List<Locator> controls, {bool up = false}) async {
    await page.mouse.move(180, 430);
    await revealFlutterControl(() async {
      for (final control in controls) {
        if (!await control.isVisible()) return false;
      }
      return true;
    }, () => page.mouse.wheel(0, up ? -160 : 160));
  }

  int? id;
  var revision = 0;
  Future<Map> change(Locator control, String kind) async {
    final (reply, _) = await (
      page.waitForResponse(
        predicate: (r) => Uri.parse(r.url()).path == '/api/tasks',
      ),
      control.tap(),
    ).wait;
    if (reply.status() != 200)
      throw StateError('Task $kind failed (${reply.status()})');
    final data = await reply.json();
    final card = (data['tasks'] as List).whereType<Map>().singleWhere(
      (item) => item['title'] == title,
    );
    id ??= card['id'] as int;
    final event = (card['events'] as List).first;
    if (card['id'] != id ||
        card['revision'] != ++revision ||
        event['kind'] != kind ||
        card['description'] != markdown ||
        card['checklist'].single['title'] != checklistTitle) {
      throw StateError('Unexpected $kind snapshot');
    }
    return card;
  }

  await role('tab', 'Tasks').tap();
  await button('New task').tap();
  await fill('Title', title);
  // Follow the visual field order. An input value alone does not establish
  // that Flutter rendered the Markdown before the checklist changes layout.
  await fill('Description · Markdown', markdown);
  await page
      .getByText('Important')
      .or(page.locator('[aria-label*="remaining Important"]'))
      .first
      .waitFor();
  await fill('Checklist item', 'Mobil');
  await button('Add').tap();
  await role('checkbox', 'Mobil').waitFor();
  await button('Remove Mobil').waitFor();
  final created = await change(button('Save'), 'created');
  if (created['checklist'].single['done'] != false ||
      created['state'] != 'todo')
    throw StateError('Unexpected initial task');
  final group = page.getByRole('group', name: 'Task #$id', exact: true);
  Locator cardButton(String label) =>
      group.getByRole('button', name: label, exact: true);
  Locator progress(int done) =>
      group.getByRole('button', name: RegExp('^$done/1 done'));
  Locator checklist({bool disabled = false}) => group.getByRole(
    'checkbox',
    name: checklistTitle,
    exact: true,
    disabled: disabled,
  );
  await cardButton(title).waitFor();
  // Select the card by its visible title even on a board with demo data.
  await fill('Search cards', title);
  await reveal([progress(0)]);
  await progress(0).tap();
  await reveal([checklist()]);
  final checked = await change(checklist(), 'edited');
  if (checked['checklist'].single['done'] != true)
    throw StateError('Checklist did not persist');
  await progress(1).tap();
  await cardButton(title).tap();
  await reveal([button('Edit Mobil')]);
  await button('Edit Mobil').tap();
  await _field(page, 'Checklist item', 'Mobil geprüft', previous: 'Mobil');
  await button('Apply').tap();
  checklistTitle = 'Mobil geprüft';
  final renamed = await change(button('Save'), 'edited');
  if (renamed['checklist'].single['done'] != true) {
    throw StateError('Renaming the checklist item cleared its progress');
  }
  await reveal([cardButton('Open')]);
  await cardButton('Open').tap();
  final moved = await change(role('menuitem', 'In work'), 'moved');
  if (moved['state'] != 'doing') throw StateError('Move did not persist');
  // Narrow boards stack the lanes vertically. A move can place the
  // destination below the visible Flutter semantics viewport.
  await role(
    'menuitem',
    'In work',
  ).waitFor(state: WaitForSelectorState.detached);
  await cardButton('Open').waitFor(state: WaitForSelectorState.detached);
  await reveal([cardButton('In work'), cardButton('0')]);
  await cardButton('0').tap();
  await fill('Comments', 'Verified');
  final commented = await change(button('Commentary'), 'comment');
  if (commented['events'].first['message'] != 'Verified')
    throw StateError('Comment did not persist');
  await cardButton('1').waitFor();
  await cardButton('Show menu').tap();
  final archived = await change(role('menuitem', 'Archiving'), 'archived');
  if (archived['archived'] != true) throw StateError('Expected archived task');
  await cardButton(title).waitFor(state: WaitForSelectorState.detached);
  await reveal([role('checkbox', 'Archive')], up: true);
  await role('checkbox', 'Archive').tap();
  await reveal([cardButton(title)]);
  await reveal([progress(1)]);
  await progress(1).tap();
  await checklist(disabled: true).waitFor();
  await progress(1).tap();
  final restored = await change(cardButton('Recovery'), 'restored');
  if (restored['archived'] != false ||
      restored['state'] != 'doing' ||
      restored['checklist'].single['done'] != true ||
      restored['events'].length != 7) {
    throw StateError('Task history was not preserved');
  }
  await cardButton(title).waitFor(state: WaitForSelectorState.detached);
  await reveal([role('checkbox', 'Archive')], up: true);
  await role('checkbox', 'Archive').tap();
  await reveal([cardButton(title)]);
  await _checkBoardWidth(page);
}

Future<void> _checkBoardWidth(Page page) async {
  final html = await page.locator('html').elementHandle();
  final size = await html.getProperty('scrollWidth');
  try {
    if ((await size.jsonValue() as num) > 390)
      throw StateError('Board exceeds viewport');
  } finally {
    await size.dispose();
    await html.dispose();
  }
}

/// A real prerequisite chain, followed by two edits of the same revision in
/// separate Flutter tabs. Keep both records visible through the title filter.
Future<void> _desktopTasks(Page page, String origin) async {
  const prefix = 'Acceptance step';
  const first = '$prefix one', second = '$prefix two';
  const renamed = '$prefix updated', stale = '$prefix stale';
  // Flutter can include the tooltip twice while a pointer hovers the icon.
  Locator icon(String label, {Locator? within}) {
    final text = RegExp.escape(label);
    final name = RegExp('^$text(?: $text)?' + r'$');
    return within == null
        ? page.getByRole('button', name: name)
        : within.getByRole('button', name: name);
  }

  Locator button(String label) => _button(page, label);
  Locator item(String label) =>
      page.getByRole('menuitem', name: label, exact: true);
  Future<void> click(String label) => button(label).click();
  Future<void> dismissMenu() async {
    // A popup can expose menu semantics before the route has keyboard focus.
    // Retry dismissal only while the same non-mutating popup is still open.
    final menu = page.getByRole('menu');
    for (var attempt = 0; attempt < 3; attempt++) {
      if (await menu.count() == 0) break;
      await page.keyboard.press('Escape');
      try {
        await menu.waitFor(
          state: WaitForSelectorState.detached,
          timeout: const Duration(seconds: 2),
        );
        break;
      } on PlaywrightTimeoutException {
        if (attempt == 2) rethrow;
      }
    }
    await page
        .getByRole('menuitem')
        .first
        .waitFor(state: WaitForSelectorState.detached);
  }

  Future<void> openCardMenu(Locator card, {required bool locked}) async {
    final control = icon('Show menu', within: card);
    final archive = item('Archiving');
    for (var attempt = 0; attempt < 3; attempt++) {
      await control.click();
      try {
        await archive.waitFor(timeout: const Duration(seconds: 3));
        break;
      } on PlaywrightTimeoutException {
        // The previous popup can still intercept a click during dismissal.
        // Retry only when no menu is open. Never retry a write.
        if (attempt == 2 || await page.getByRole('menuitem').count() != 0) {
          rethrow;
        }
      }
    }
    await page
        .getByRole('menuitem', name: 'Archiving', exact: true, disabled: locked)
        .waitFor();
  }

  Future<Map> save(String step) =>
      _taskReply(page, button('Save'), null, step: step);
  Map task(Map snapshot, String title) => (snapshot['tasks'] as List)
      .whereType<Map>()
      .singleWhere((row) => row['title'] == title);
  Future<Map> move(Locator from, String to) async {
    // With a sprint progress row the last card's title and menu can be
    // visible while its state control is still outside Flutter's viewport.
    await page.mouse.move(640, 430);
    await revealFlutterControl(from.isVisible, () => page.mouse.wheel(0, 160));
    await from.click();
    await item(to).hover();
    final data = await _taskReply(page, item(to), null, step: 'move to $to');
    await item(to).waitFor(state: WaitForSelectorState.detached);
    return data;
  }

  Future<void> onlyOurCards(Page tab) async {
    await _button(tab, 'Tasks').click();
    await _button(tab, 'Reset').click();
    // The board can move focus while filtering, as in the mobile journey.
    final search = tab.getByRole('textbox', name: 'Search cards', exact: true);
    await search.click();
    await fillEditor(prefix, search.fill, search.inputValue);
    await _button(
      tab,
      'Web test',
    ).waitFor(state: WaitForSelectorState.detached);
    await _button(
      tab,
      'Probe · Reading the setup check',
    ).waitFor(state: WaitForSelectorState.detached);
  }

  // Start without any in-memory selection left by the sprint rehearsal.
  await _reloadFlutter(page);
  await onlyOurCards(page);
  await click('New task');
  await _field(page, 'Title', first);
  final id = task(await save('create prerequisite'), first)['id'];
  await button(first).waitFor();
  await click('New task');
  await _field(page, 'Title', second);
  await click('Add prerequisite');
  await item('#$id $first').click();
  final removeDependency = icon('Remove prerequisite #$id');
  await removeDependency.waitFor();
  final linked = await save('create dependent');
  final child = task(linked, second);
  final parentCard = page.getByRole('group', name: 'Task #$id', exact: true);
  final childCard = page.getByRole(
    'group',
    name: 'Task #${child["id"]}',
    exact: true,
  );
  await parentCard.getByRole('button', name: first, exact: true).waitFor();
  await childCard.getByRole('button', name: second, exact: true).waitFor();
  if (child['blocked'] != true ||
      child['blockers'].single != id ||
      task(linked, first)['archiveLocked'] != true) {
    throw StateError('Missing prerequisite or archive restriction');
  }
  final reason = 'Blocked · Wait for #$id $first';
  final waiting = childCard
      .getByText(reason)
      .or(childCard.locator('[aria-label*="$reason"]'))
      .first;
  await waiting.waitFor();
  final filter = page.getByRole('checkbox', name: 'Blocked', exact: true);
  await filter.click();
  await button(first).waitFor(state: WaitForSelectorState.detached);
  await button(second).waitFor();
  await childCard.getByRole('button', name: 'Open', exact: true).click();
  await item('Open').waitFor();
  if (await page.getByRole('menuitem').count() != 1) {
    throw StateError('Blocked card offered another state');
  }
  await dismissMenu();
  await filter.click();
  await button(first).waitFor();
  await openCardMenu(parentCard, locked: true);
  await dismissMenu();
  final done = await move(
    parentCard.getByRole('button', name: 'Open', exact: true),
    'Done',
  );
  if (task(done, second)['blocked'] != false ||
      task(done, first)['state'] != 'done') {
    throw StateError('Completing prerequisite did not unblock work');
  }
  await waiting.waitFor(state: WaitForSelectorState.detached);
  await move(
    childCard.getByRole('button', name: 'Open', exact: true),
    'In work',
  );
  final reopened = await move(
    parentCard.getByRole('button', name: 'Done', exact: true),
    'Open',
  );
  if (task(reopened, second)['state'] != 'doing' ||
      task(reopened, second)['blocked'] != true) {
    throw StateError('Reopening lost active dependent work');
  }
  await waiting.waitFor();
  await button('In work').waitFor();
  await button('Done').waitFor(state: WaitForSelectorState.detached);
  await click(second);
  await page.getByRole('alertdialog').waitFor();
  await removeDependency.click();
  await removeDependency.waitFor(state: WaitForSelectorState.detached);
  final removed = await save('remove dependency');
  if (task(removed, second)['dependsOn'].isNotEmpty ||
      task(removed, first)['archiveLocked'] != false) {
    throw StateError('Dependency removal did not restore archiving');
  }
  await waiting.waitFor(state: WaitForSelectorState.detached);
  await openCardMenu(parentCard, locked: false);
  await dismissMenu();

  await click(first);
  await _field(page, 'Title', stale, previous: first);
  final other = await page.context().newPage();
  late final int written;
  try {
    await other.goto(origin, waitUntil: WaitUntilState.domcontentloaded);
    await other.locator('flt-semantics-placeholder').dispatchEvent('click');
    await _button(other, 'Tasks').click();
    final title = other
        .getByRole('group', name: 'Task #$id', exact: true)
        .getByRole('button', name: first, exact: true);
    await other.mouse.move(640, 430);
    await revealFlutterControl(
      title.isVisible,
      () => other.mouse.wheel(0, 160),
    );
    await title.click();
    await _field(other, 'Title', renamed, previous: first);
    final updated = await _taskReply(
      other,
      _button(other, 'Save'),
      null,
      step: 'update from second tab',
    );
    written = task(updated, renamed)['revision'] as int;
    await _button(other, renamed).waitFor();
  } finally {
    await other.close();
  }
  final (reply, _) = await (
    page.waitForResponse(
      predicate: (r) => Uri.parse(r.url()).path == '/api/tasks',
    ),
    click('Save'),
  ).wait;
  if (reply.status() != 409) throw StateError('Stale edit accepted');
  await page
      .getByRole(
        'alert',
        name: 'This card has since been changed. The current status has been loaded.',
        exact: true,
      )
      .waitFor();
  await button(renamed).waitFor();
  if (await button(stale).count() != 0 ||
      written != task(removed, first)['revision'] + 1) {
    throw StateError('Stale editor lost the winning revision');
  }
  await page
      .getByRole(
        'button',
        name: RegExp(r'^Communications \d+(?: Communications)?$'),
      )
      .click();
  await page
      .getByRole(
        'button',
        name: RegExp('^$renamed .*Task updated', dotAll: true),
      )
      .waitFor();
  await click('All as read');
  await page.getByRole('button', name: 'All as read', disabled: true).waitFor();
  await page.getByRole('checkbox', name: 'Only problems').waitFor();
  await icon('Close').click();
  await click('Overview');
  await button('Check setup').waitFor();
}
