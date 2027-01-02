import { expect, test } from 'e2e';

// Each test's app.open() is a fresh launch, so every test starts from the seeded sample data.

test('the Inbox renders the seeded groups', async ({ app, screen }) => {
  await app.open();

  await expect(screen.getByTestId('section.todo')).toBeVisible();
  await expect(screen.getByTestId('count.todo')).toHaveText('5');
  await expect(screen.getByTestId('count.saved')).toHaveText('4');
  await expect(screen.getByTestId('scope.todo')).toHaveText('To do · 5');
});

test('ticking a Do task updates the counts', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('check.Pay electricity bill').tap();

  await expect(screen.getByTestId('scope.todo')).toHaveText('To do · 4');
});

test('the capture bar adds an Inbox item', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('capture').fill('Buy oat milk');
  await screen.getByTestId('capture').press('Enter');

  await expect(screen.getByTestId('count.saved')).toHaveText('5');
});

test('the Notes tab opens a note with its backlinks', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Notes').tap();
  await expect(screen.getByTestId('count.notes')).toHaveText('6');
  await screen.getByTestId('note.Nook data model').tap();

  await expect(screen.getByTestId('note.title').first()).toHaveText('Nook data model');
  await expect(screen.getByTestId('count.note.backlinks')).toHaveText('2');
});

test('long-pressing a task opens its row menu, and Delete removes it', async ({ app, screen }) => {
  await app.open();

  // The row is its check and its open button; press the open part.
  await screen.getByTestId('open.Pay electricity bill').longPress({ duration: 900 });
  await expect(screen.getByTestId('rowMenu')).toBeVisible();
  await screen.getByTestId('rowMenu.Delete').tap();

  await expect(screen.getByTestId('rowMenu')).toBeHidden();
  await expect(screen.getByTestId('task.Pay electricity bill')).toBeHidden();
  await expect(screen.getByTestId('count.todo')).toHaveText('4');
});

test('the Inbox holds the day plan, with no Today tab', async ({ app, screen }) => {
  await app.open();

  await expect(screen.getByTestId('section.today')).toBeVisible();
  await expect(screen.getByTestId('today.left')).toBeVisible();
  await screen.getByTestId('today.toggle').tap();
  // Late in the day the timeline reaches to now and can push the day note below the fold.
  await screen.scrollUntilVisible(screen.getByTestId('today.note'));
  await expect(screen.getByTestId('today.note')).toBeVisible();
  await expect(screen.getByTestId('today')).toBeVisible();
  await expect(screen.getByRole('tab', 'Tasks')).toBeVisible();
  await expect(screen.getByRole('tab', 'Today')).toBeHidden();
});

test('the Note pill files the capture in Notes, not the Inbox', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('capture').fill('Gift ideas for Mum');
  // The pills slide in with the keyboard; a tap during that slide can miss, so retry until Note is selected.
  await expect(async () => {
    await screen.getByTestId('capture.note').tap();
    await expect(screen.getByTestId('capture.note')).toBeSelected({ timeout: 1500 });
  }).toPass({ timeout: 10000 });
  await screen.getByTestId('capture.send').tap();

  await expect(screen.getByTestId('toast').first()).toHaveText('Added to Notes');
  await expect(screen.getByTestId('count.saved')).toHaveText('4');
  // Return on the emptied field ends editing, so the keyboard leaves the tab bar.
  await screen.getByTestId('capture').press('Enter');
  await screen.getByLabel('Notes').tap();
  await expect(screen.getByTestId('count.notes')).toHaveText('7');
  await expect(screen.getByTestId('note.Gift ideas for Mum')).toBeVisible();
});
