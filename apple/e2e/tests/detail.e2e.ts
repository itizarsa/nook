import { expect, test } from 'e2e';

// Tasks open a detail: title and note edits, quadrant, a date and time, from every list that shows them.

// A tap while the sheet is still sliding in misses its button.
const sheetSettles = () => new Promise((done) => setTimeout(done, 1000));

test('tapping an Inbox task opens its detail, and its edits land', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('open.Pay electricity bill').tap();
  await expect(screen.getByTestId('taskDetail')).toBeVisible();
  await expect(screen.getByTestId('detail.quadrant')).toHaveText('Do');

  await screen.getByTestId('detail.title').fill('Pay the electricity bill');
  await screen.getByTestId('detail.done').tap();
  await screen.getByTestId('detail.quadrant').tap();
  await screen.getByRole('button', 'Plan').tap();
  await expect(screen.getByTestId('detail.quadrant')).toHaveText('Plan');

  await screen.getByTestId('detail.schedule').tap();
  await screen.getByLabel('Pick a date and time').tap();
  await expect(screen.getByTestId('detail.schedule.date')).toBeVisible();
  await sheetSettles();
  await screen.getByTestId('detail.schedule.done').tap();
  await screen.getByTestId('detail.schedule.clear').tap();
  await expect(screen.getByTestId('detail.schedule')).toBeVisible();

  await screen.getByRole('button', 'Back').tap();
  await expect(screen.getByTestId('task.Pay the electricity bill')).toBeVisible();
  await screen.getByLabel('Tasks').tap();
  await expect(screen.getByTestId('matrix.count.plan')).toHaveText('6');
});

test('deleting from the task detail removes it with an Undo toast', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('open.Pay electricity bill').tap();
  await screen.getByTestId('detail.more').tap();
  await screen.getByLabel('Delete').tap();

  await expect(screen.getByTestId('taskDetail')).toBeHidden();
  await expect(screen.getByTestId('toast').first()).toHaveText('Deleted');
  await expect(screen.getByTestId('task.Pay electricity bill')).toBeHidden();
  await expect(screen.getByTestId('count.todo')).toHaveText('4');
});

test('the row menu picks a date and time in the task detail', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('open.Ask landlord about water meter').longPress({ duration: 900 });
  await screen.getByTestId('rowMenu.Schedule').tap();
  await screen.getByTestId('rowMenu.Pick date & time…').tap();
  // The picker is a sheet, which hides the detail under it from accessibility.
  await expect(screen.getByTestId('detail.schedule.date')).toBeVisible();
  await sheetSettles();
  await screen.getByTestId('detail.schedule.done').tap();
  await expect(screen.getByTestId('taskDetail')).toBeVisible();
});

test('Tasks and Completed rows open the task detail', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Tasks').tap();
  await screen.getByTestId('matrix.card.drop').tap();
  await screen.getByTestId('open.Clean Downloads folder').tap();
  await expect(screen.getByTestId('detail.quadrant')).toHaveText('Drop');
  await screen.getByRole('button', 'Back').tap();

  await screen.scrollTo('bottom');
  await screen.getByTestId('completed.toggle').tap();
  await screen.scrollTo('bottom');
  await screen.getByTestId('open.Fix Cloudflare Access JWT expiry').tap();
  await expect(screen.getByTestId('taskDetail')).toBeVisible();
});

test('a timeline block opens its task', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('today.toggle').tap();
  await screen.getByTestId('block.Write the Nook data model doc').tap();
  await expect(screen.getByTestId('taskDetail')).toBeVisible();
  await expect(screen.getByTestId('detail.quadrant')).toHaveText('Do');
});
