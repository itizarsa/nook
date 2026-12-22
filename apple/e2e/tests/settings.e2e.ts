import { test } from '@e2e-dev/mobile';
import { expect } from 'e2e';

// The real Google login can't run in CI: these check the signed-out and the injected signed-in states.

test('signed out, Settings offers Sign in with Google and the seeded data still works', async ({ app, screen }) => {
  await app.open();

  await expect(screen.getByTestId('count.todo')).toHaveText('5');
  await screen.getByTestId('check.Pay electricity bill').tap();
  await expect(screen.getByTestId('pill.todo')).toHaveText('2 to do');

  await screen.getByTestId('settings').tap();
  await expect(screen.getByTestId('auth.signIn')).toBeVisible();
  await expect(screen.getByTestId('sync.status')).toHaveText('Sync is off until you sign in.');
});

test('signed in, Settings shows the account and Sign out returns to signed out', async ({ device, screen }) => {
  await device.openApp('dev.itizarsa.nook.ios', {
    relaunch: true,
    launchArguments: ['-uitest', 'YES', '-uitestSignedIn', 'YES'],
  });

  await screen.getByTestId('settings').tap();
  await expect(screen.getByTestId('auth.account')).toHaveText('owner@example.com');

  await screen.getByTestId('auth.signOut').tap();

  await expect(screen.getByTestId('auth.signIn')).toBeVisible();
});
