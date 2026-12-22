import { expect, test } from 'e2e';

// Each test's app.open() is a fresh launch, so every test starts from the seeded sample data.

test('the Inbox renders the seeded groups', async ({ app, screen }) => {
  await app.open();

  await expect(screen.getByTestId('section.todo')).toBeVisible();
  await expect(screen.getByTestId('count.todo')).toHaveText('5');
  await expect(screen.getByTestId('count.saved')).toHaveText('4');
  await expect(screen.getByTestId('count.answered')).toHaveText('2');
  await expect(screen.getByTestId('pill.needs')).toHaveText('2 agents');
  await expect(screen.getByTestId('pill.todo')).toHaveText('3 to do');
  await expect(screen.getByTestId('question-card')).toBeVisible();
});

test('answering a question moves it to Answered', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('choice.Before').tap();

  await expect(screen.getByTestId('pill.needs')).toHaveText('1 agent');
  await expect(screen.getByTestId('count.answered')).toHaveText('3');
  await expect(screen.getByTestId('choice./mcp')).toBeVisible();
});

test('ticking a Do task updates the counts', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('check.Pay electricity bill').tap();

  await expect(screen.getByTestId('pill.todo')).toHaveText('2 to do');
});

test('the capture bar adds an Inbox item', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('capture').fill('Buy oat milk');
  await screen.getByTestId('capture').press('Enter');

  await expect(screen.getByTestId('count.saved')).toHaveText('5');
});
