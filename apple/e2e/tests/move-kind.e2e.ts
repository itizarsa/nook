import { expect, test } from 'e2e';

// The Library holds links, images and videos; a text entry reads as a note and lists in Notes.

test('a text entry lists in Notes, not the Library', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Library').tap();
  await expect(screen.getByTestId('library.kind.text')).not.toBeVisible();

  await screen.getByLabel('Notes').tap();
  await expect(screen.getByTestId('count.notes')).toHaveText('6');
  await screen.scrollUntilVisible(screen.getByTestId('note.Ledger migration notes from Claude'));
  await expect(screen.getByTestId('note.Ledger migration notes from Claude')).toBeVisible();
});
