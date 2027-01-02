import { expect, test } from 'e2e';

test('#tags typed in the capture bar leave the title', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('capture').fill('Buy oat milk #errands');
  await screen.getByTestId('capture').press('Enter');

  await expect(screen.getByTestId('count.saved')).toHaveText('5');
  await expect(screen.getByTestId('saved.Buy oat milk')).toBeVisible();
});

test('an item detail adds and removes tags', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Library').tap();
  await screen.scrollTo('bottom');
  await screen.getByTestId('library.SideStore: install guide').tap();
  await screen.getByTestId('tags.add').fill('reading');
  await screen.getByTestId('tags.add').press('Enter');
  await expect(screen.getByTestId('tag.reading')).toBeVisible();

  await screen.getByTestId('tag.reading').tap();
  await expect(screen.getByTestId('tag.reading')).toBeHidden();
});
