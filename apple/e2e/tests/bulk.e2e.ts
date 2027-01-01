import { expect, test } from 'e2e';

// Bulk actions on the Inbox: Saved's "Move all out", and Select mode. Each has one Undo.

test('Move all out files every saved item, and one Undo puts them back', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('scope.saved').tap();
  await screen.getByTestId('saved.moveAll').tap();
  await expect(screen.getByTestId('count.saved')).toHaveText('0');
  await expect(screen.getByTestId('toast').first()).toHaveText('Moved 4 items out of Inbox');

  await screen.getByTestId('toast.undo').tap();
  await expect(screen.getByTestId('count.saved')).toHaveText('4');
});

test('Select picks rows and moves them out of the Inbox', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('scope.saved').tap();
  await screen.getByTestId('select').tap();
  await screen.getByTestId('saved.Rules of Durable Objects').tap();
  await screen.getByTestId('saved.Whiteboard: inbox triage flow').tap();
  await expect(screen.getByTestId('select.count')).toHaveText('2 selected');

  await screen.getByTestId('select.moveOut').tap();
  await expect(screen.getByTestId('count.saved')).toHaveText('2');
  await expect(screen.getByTestId('select.done')).toBeHidden();
});
