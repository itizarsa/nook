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

test('a note renders nested checklists, and ticking one toggles that line', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Notes').tap();
  await screen.getByTestId('note.Ledger March import').tap();
  await expect(screen.getByText('netbanking')).toBeVisible();
  await screen.getByLabel('Savings account').tap();
  await expect(screen.getByRole('button', 'Savings account')).toBeSelected();
  await expect(screen.getByRole('button', 'Credit card')).toBeSelected();
  await expect(screen.getByRole('button', 'Check totals against the bank CSV')).not.toBeSelected();
});
