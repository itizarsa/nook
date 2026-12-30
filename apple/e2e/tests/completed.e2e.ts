import { expect, test } from 'e2e';

// Done tasks leave To do and the quadrant lists for one collapsed Completed section.

test('ticking a task moves it to Completed, and un-ticking moves it back', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('check.Pay electricity bill').tap();
  await expect(screen.getByTestId('count.todo')).toHaveText('4');
  await expect(screen.getByTestId('count.completed')).toHaveText('1');
  await expect(screen.getByTestId('task.Pay electricity bill')).toBeHidden();

  await screen.getByTestId('completed.toggle').tap();
  // Opened, the section runs under the capture bar; scroll it clear before tapping a row.
  await screen.scrollTo('bottom');
  await expect(screen.getByTestId('task.Pay electricity bill')).toBeVisible();
  await screen.getByTestId('check.Pay electricity bill').tap();

  await screen.scrollTo('top');
  await expect(screen.getByTestId('count.todo')).toHaveText('5');
  await expect(screen.getByTestId('section.completed')).toBeHidden();
});

test('Clear deletes the completed tasks after confirming', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('check.Pay electricity bill').tap();
  await screen.getByTestId('completed.clear').tap();
  await screen.getByTestId('completed.clear.confirm').first().tap();

  await expect(screen.getByTestId('toast').first()).toHaveText('Cleared 1 task');
  await expect(screen.getByTestId('section.completed')).toBeHidden();
  await expect(screen.getByTestId('count.todo')).toHaveText('4');
});

test('the Matrix shows one Completed section across quadrants', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Matrix').tap();
  await expect(screen.getByTestId('count.completed')).toHaveText('1');
  await screen.getByTestId('matrix.card.plan').tap();
  await expect(screen.getByTestId('count.completed')).toHaveText('1');
});
