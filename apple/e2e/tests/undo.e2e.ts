import { expect, test } from 'e2e';

// Deletes are soft, so the toast's Undo brings them back.

test('Undo in the toast restores a deleted task', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('open.Pay electricity bill').longPress({ duration: 900 });
  await screen.getByTestId('rowMenu.Delete').tap();
  await expect(screen.getByTestId('count.todo')).toHaveText('4');
  await expect(screen.getByTestId('toast').first()).toHaveText('Deleted');

  await screen.getByTestId('toast.undo').tap();
  await expect(screen.getByTestId('count.todo')).toHaveText('5');
  await expect(screen.getByTestId('task.Pay electricity bill')).toBeVisible();
});

test('Undo brings back the tasks Clear removed', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('check.Pay electricity bill').tap();
  await screen.getByTestId('completed.clear').tap();
  await expect(screen.getByTestId('section.completed')).toBeHidden();

  await screen.getByTestId('toast.undo').tap();
  await expect(screen.getByTestId('count.completed')).toHaveText('1');
});
