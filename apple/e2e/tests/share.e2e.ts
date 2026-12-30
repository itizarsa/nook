import { test } from '@e2e-dev/mobile';
import { expect } from 'e2e';

// The Share Extension only writes pending captures into the App Group; the app takes them in on launch.
// `-uitestCaptures` leaves three (a link with a note, text and an image) through the same NookKit code
// the extension uses, so this drives the app's side of the hand-off.

test('shares left by the Share Extension land in the Inbox on launch', async ({ device, screen }) => {
  await device.openApp('me.arshath.nook.ios', {
    relaunch: true,
    launchArguments: ['-uitest', 'YES', '-uitestCaptures', 'YES'],
  });

  await expect(screen.getByTestId('count.saved')).toHaveText('7');
  await screen.getByTestId('scope.saved').tap();
  await expect(screen.getByTestId('saved.Swift Testing')).toBeVisible();
  await expect(screen.getByTestId('saved.Shared quote')).toBeVisible();
  await expect(screen.getByTestId('saved.Shared photo')).toBeVisible();
});


test('a share sent to Do lands as a Do task with the link attached', async ({ device, screen }) => {
  await device.openApp('me.arshath.nook.ios', {
    relaunch: true,
    launchArguments: ['-uitest', 'YES', '-uitestCaptures', 'YES'],
  });

  await expect(screen.getByTestId('task.Try Swift Charts')).toBeVisible();
  await expect(screen.getByTestId('count.todo')).toHaveText('6');
  await expect(screen.getByTestId('count.saved')).toHaveText('7');

  await screen.getByLabel('Matrix').tap();
  await expect(screen.getByTestId('matrix.task.Try Swift Charts')).toBeVisible();

  // The link waits in the Library, and its detail shows the task that mentions it.
  await screen.getByLabel('Library').tap();
  await screen.getByTestId('library.Swift Charts').tap();
  await expect(screen.getByTestId('detail.title')).toHaveText('Swift Charts');
  await expect(screen.getByTestId('count.detail.backlinks')).toHaveText('1');
});

test('a share sent to Note lands in Notes with its text and the link attached', async ({ device, screen }) => {
  await device.openApp('me.arshath.nook.ios', {
    relaunch: true,
    launchArguments: ['-uitest', 'YES', '-uitestCaptures', 'YES'],
  });

  // Nothing of it waits in the Inbox.
  await expect(screen.getByTestId('count.saved')).toHaveText('7');
  await screen.getByLabel('Notes').tap();
  await screen.getByTestId('note.Shared reading list').tap();
  await expect(screen.getByTestId('note.title').first()).toHaveText('Shared reading list');

  await screen.getByLabel('Library').tap();
  await screen.getByTestId('library.Swift Book').tap();
  await expect(screen.getByTestId('count.detail.backlinks')).toHaveText('1');
});
