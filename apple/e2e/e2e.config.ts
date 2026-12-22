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
        bundleId: 'dev.itizarsa.nook.ios',
        launchArguments: ['-uitest', 'YES'],
      },
    },
  ],
  workers: 1,
} satisfies E2EConfig;
