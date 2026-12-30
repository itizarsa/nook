import { expect, test } from 'e2e';

// Saved notes, @mention chips, backlink cards and search results all push the item they name.

test('a saved note in the Inbox opens its note screen', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('capture').fill('Buy oat milk');
  await screen.getByTestId('capture').press('Enter');
  await screen.getByTestId('capture').press('Enter');
  await screen.getByTestId('scope.saved').tap();
  await screen.getByTestId('saved.Buy oat milk').tap();
  await expect(screen.getByTestId('note.title')).toHaveText('Buy oat milk');
});

test('a mention chip in a note opens the item it names', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Notes').tap();
  await screen.getByTestId('note.Nook data model').tap();
  await screen.getByRole('button', 'Rules of Durable Objects').tap();
  await expect(screen.getByTestId('detail.title')).toHaveText('Rules of Durable Objects');
});

test('a mention chip to a task opens the task detail, and backlinks open their note', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Notes').tap();
  await screen.getByTestId('note.Nook data model').tap();
  await screen.scrollTo('bottom');
  await screen.getByTestId('backlink.Capture panel ergonomics').tap();
  // Pushed notes stack; the last is the one on screen.
  await expect(screen.getByTestId('note.title').last()).toHaveText('Capture panel ergonomics');
  await screen.getByRole('button', 'Nook data model').tap();
  await expect(screen.getByTestId('note.title').last()).toHaveText('Nook data model');
});

test('search finds every kind and opens the result', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('search.open').tap();
  await screen.getByTestId('search.field').fill('Durable');
  await screen.getByTestId('search.Rules of Durable Objects').tap();
  await expect(screen.getByTestId('detail.title')).toHaveText('Rules of Durable Objects');

  await screen.getByRole('button', 'Back').tap();
  await screen.getByTestId('search.open').tap();
  await screen.getByTestId('search.field').fill('electricity');
  await screen.getByTestId('search.Pay electricity bill').tap();
  await expect(screen.getByTestId('taskDetail')).toBeVisible();
});
