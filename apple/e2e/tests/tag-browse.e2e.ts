import { expect, test } from 'e2e';

// Tags take the place of folders: Notes and Library list them, and a tag chip opens its items.

test('the tag list opens a tag, and a chip on a note opens another', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Notes').tap();
  await screen.getByTestId('notes.tags').tap();
  await screen.getByTestId('tags.nook').tap();
  await expect(screen.getByTestId('tagged.Ledger March import')).toBeVisible();

  await screen.getByTestId('tagged.Ledger March import').tap();
  await screen.getByTestId('tagchip.finance').tap();
  await expect(screen.getByTestId('tagScreen')).toBeVisible();
  await expect(screen.getByTestId('count.tag')).toHaveText('1');
});
