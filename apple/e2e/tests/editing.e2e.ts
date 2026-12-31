import { expect, test } from 'e2e';

// Notes are written on the phone, the day note too, and tasks are added where they are listed.

test('New Note opens a blank note to write, and it lists in Notes', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Notes').tap();
  await screen.getByTestId('notes.new').tap();
  await screen.getByTestId('note.edit.title').fill('Packing list');
  await screen.getByTestId('note.edit.body').fill('Passport and charger');
  await screen.getByTestId('note.done').tap();

  await expect(screen.getByTestId('note.title')).toHaveText('Packing list');
  await expect(screen.getByText('Passport')).toBeVisible();
  await screen.getByRole('button', 'Back').tap();
  // Four notes and the two text entries, which read as notes, then this one.
  await expect(screen.getByTestId('count.notes')).toHaveText('7');
  await expect(screen.getByTestId('note.Packing list')).toBeVisible();
});

test('an existing note edits in place', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Notes').tap();
  // Search brings the note to the top; scrolled into view it can sit under the tab bar, which takes the tap.
  await screen.getByTestId('notes.search').fill('Cloudflare');
  await screen.getByTestId('note.Cloudflare MCP notes').tap();
  await screen.getByTestId('note.edit').tap();
  await screen.getByTestId('note.edit.title').fill('Cloudflare MCP');
  await screen.getByTestId('note.done').tap();
  await expect(screen.getByTestId('note.title')).toHaveText('Cloudflare MCP');
});

/** Another day in this week's strip (weeks start on Monday), as `yyyy-MM-dd`. */
function otherDayThisWeek(): string {
  const d = new Date();
  const monday = new Date(d.getFullYear(), d.getMonth(), d.getDate() - ((d.getDay() + 6) % 7));
  const pick = monday.getDate() === d.getDate() ? new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + 1) : monday;
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${pick.getFullYear()}-${pad(pick.getMonth() + 1)}-${pad(pick.getDate())}`;
}

test('the day note is written from the Today section', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('today.toggle').tap();
  // A day with no note yet; the seeded one is long.
  await screen.getByTestId(`day.${otherDayThisWeek()}`).tap();
  await screen.scrollUntilVisible(screen.getByTestId('today.note.edit'));
  await screen.getByTestId('today.note.edit').tap();
  await screen.getByTestId('today.note.field').fill('Quiet day');
  await screen.getByTestId('today.note.save').tap();
  await expect(screen.getByText('Quiet')).toBeVisible();
});

test('a Matrix quadrant adds a task inline', async ({ app, screen }) => {
  await app.open();

  await screen.getByLabel('Matrix').tap();
  await screen.getByTestId('matrix.card.delegate').tap();
  await screen.getByTestId('matrix.add').fill('Ask Ravi for the keys');
  await screen.getByTestId('matrix.add').press('Enter');
  await expect(screen.getByTestId('matrix.count.delegate')).toHaveText('3');
  await expect(screen.getByTestId('matrix.task.Ask Ravi for the keys')).toBeVisible();
});

test('the Today section adds a task to the day', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('today.toggle').tap();
  await screen.scrollUntilVisible(screen.getByTestId('today.add'));
  await screen.getByTestId('today.add').fill('Call the bank');
  await screen.getByTestId('today.add').press('Enter');
  // The row stays focused for the next task; Return on the empty field ends editing.
  await screen.getByTestId('today.add').press('Enter');
  await screen.getByLabel('Matrix').tap();
  await expect(screen.getByTestId('matrix.count.do')).toHaveText('4');
});
