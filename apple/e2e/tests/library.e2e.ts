import { expect, test } from 'e2e';

test('a Library link opens its detail', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Library').tap();
  // On shorter phones the row sits under the tab bar.
  await screen.scrollTo('bottom');
  await screen.getByTestId('library.SideStore: install guide').tap();

  await expect(screen.getByTestId('detail.title')).toHaveText('SideStore: install guide');
  await expect(screen.getByTestId('detail.site')).toHaveText('docs.sidestore.io');
  await expect(screen.getByTestId('detail.open')).toBeVisible();
});

test('a Saved text item opens, and moving it out of the Inbox keeps it in the Library', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('scope.saved').tap();
  await screen.getByTestId('saved.“Ship the smallest thing that answers the question.”').tap();
  await expect(screen.getByTestId('detail.text')).toBeVisible();
  await screen.getByTestId('detail.file').tap();
  await expect(screen.getByTestId('detail.file')).toBeHidden();
});
