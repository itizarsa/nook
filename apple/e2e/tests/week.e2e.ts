import { expect, test } from 'e2e';

// The simulator shares the host's time zone, so local dates here match the app's.
function day(offset: number): string {
  const d = new Date();
  d.setDate(d.getDate() + offset);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

test('the week strip pages by week and returns to today', async ({ app, screen }) => {
  await app.open();

  await screen.getByTestId('today.toggle').tap();
  await expect(screen.getByTestId('week.today')).toBeHidden();

  await screen.getByTestId('week.next').tap();
  await expect(screen.getByTestId(`today.day.${day(7)}`)).toBeSelected();
  await expect(screen.getByTestId('week.today')).toBeVisible();

  await screen.getByTestId('week.prev').tap();
  await screen.getByTestId('week.prev').tap();
  await expect(screen.getByTestId(`today.day.${day(-7)}`)).toBeSelected();

  await screen.getByTestId('week.today').tap();
  await expect(screen.getByTestId(`today.day.${day(0)}`)).toBeSelected();
  await expect(screen.getByTestId('week.today')).toBeHidden();
});
