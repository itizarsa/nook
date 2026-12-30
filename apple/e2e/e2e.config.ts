import type { E2EConfig } from 'e2e';
import { mobile } from '@e2e-dev/mobile';

// Locator-only suite: no agent, no model, no API key.
// The app starts on a fresh in-memory database with the sample data when launched with -uitest.
export default {
  targets: [
    {
      name: 'ios',
      engine: mobile({ platform: 'ios' }),
      app: {
        bundleId: 'me.arshath.nook.ios',
        launchArguments: ['-uitest', 'YES'],
      },
    },
  ],
  workers: 1,
  // CI's simulator is slow enough that a snapshot now and then times out; a retry tells that from a real failure.
  retries: process.env.CI ? 2 : 0,
  // Right after launch with shares to file, CI's simulator can take longer than the default 30 s for one step.
  actionTimeout: process.env.CI ? 60000 : 30000,
} satisfies E2EConfig;
