import { test } from '@e2e-dev/mobile';
import { expect } from 'e2e';

// The real Google login can't run in CI: these check the signed-out and the injected signed-in states.

test('signed out, Settings offers Sign in with Google and the seeded data still works', async ({ app, screen }) => {
  await app.open();

  await expect(screen.getByTestId('count.todo')).toHaveText('5');
  await screen.getByTestId('check.Pay electricity bill').tap();
  await expect(screen.getByTestId('scope.todo')).toHaveText('To do · 4');

  await screen.getByRole('button', 'Settings').tap();
  await expect(screen.getByRole('button', 'Sign in with Google')).toBeVisible();
  await expect(screen.getByTestId('sync.status').first()).toHaveText('Sync is off until you sign in.');
});

test('signed in, Settings shows the account and Sign out returns to signed out', async ({ device, screen }) => {
  await device.openApp('dev.itizarsa.nook.ios', {
    relaunch: true,
    launchArguments: ['-uitest', 'YES', '-uitestSignedIn', 'YES'],
  });

  await screen.getByRole('button', 'Settings').tap();
  await expect(screen.getByTestId('auth.account').first()).toHaveText('owner@example.com');

  await screen.getByRole('button', 'Sign out').tap();

  await expect(screen.getByRole('button', 'Sign in with Google')).toBeVisible();
});
