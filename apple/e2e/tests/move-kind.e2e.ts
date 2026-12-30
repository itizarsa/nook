import { expect, test } from 'e2e';

// A Library text entry moves to Notes and back, keeping its title.

test('a text entry moves to Notes from the row menu, and back to the Library', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Library').tap();
  await screen.getByTestId('library.kind.text').tap();
  await screen.getByTestId('library.Ledger migration notes from Claude').longPress({ duration: 900 });
  await screen.getByTestId('rowMenu.Move to Notes').tap();
  await expect(screen.getByTestId('toast').first()).toHaveText('Moved to Notes');

  await screen.getByLabel('Notes').tap();
  await expect(screen.getByTestId('count.notes')).toHaveText('5');
  await screen.getByTestId('note.Ledger migration notes from Claude').longPress({ duration: 900 });
  await screen.getByTestId('rowMenu.Move to Library').tap();

  await expect(screen.getByTestId('count.notes')).toHaveText('4');
  await screen.getByLabel('Library').tap();
  await expect(screen.getByTestId('library.Ledger migration notes from Claude')).toBeVisible();
});

test('a text detail moves to Notes from its ⋯ menu', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Library').tap();
  await screen.getByTestId('library.kind.text').tap();
  await screen.getByTestId('library.Ledger migration notes from Claude').tap();
  await screen.getByTestId('detail.more').tap();
  await screen.getByLabel('Move to Notes').tap();

  await expect(screen.getByTestId('toast').first()).toHaveText('Moved to Notes');
  await screen.getByLabel('Notes').tap();
  await expect(screen.getByTestId('note.Ledger migration notes from Claude')).toBeVisible();
});
