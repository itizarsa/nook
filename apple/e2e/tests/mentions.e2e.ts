import { expect, test } from 'e2e';

// Typing @ in a body editor offers items to mention; the picked one shows the note under "Mentioned in".

test('@ in a note picks an item to mention, and the item lists the note as a backlink', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Notes').tap();
  // Search brings the note to the top; scrolled into view it can sit under the tab bar, which takes the tap.
  await screen.getByTestId('notes.search').fill('Cloudflare');
  await screen.getByTestId('note.Cloudflare MCP notes').tap();
  await screen.getByTestId('note.edit').tap();
  await screen.getByTestId('note.edit.body').fill('Install with @SideSt');

  await expect(screen.getByTestId('mention.suggestions')).toBeVisible();
  await screen.getByTestId('mention.SideStore: install guide').tap();
  await expect(screen.getByTestId('mention.suggestions')).not.toBeVisible();
  await screen.getByTestId('note.done').tap();

  // The note body renders the token as a chip that opens the item.
  await screen.getByText('SideStore: install guide').tap();
  await expect(screen.getByTestId('section.detail.backlinks')).toBeVisible();
  await expect(screen.getByTestId('backlink.Cloudflare MCP notes')).toBeVisible();
});
